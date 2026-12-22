import Darwin
import Foundation

public struct MeasurementConfiguration: Sendable {
    public var samples: Int
    public var processes: Int
    public var iterations: Int?

    public init(samples: Int = 7, processes: Int = 3, iterations: Int? = nil) {
        self.samples = samples
        self.processes = processes
        self.iterations = iterations
    }
}

public struct ChildMeasurement: Codable, Equatable, Sendable {
    public let workloadID: String
    public let metric: PerformanceMetric
    public let checksum: String
    public let samples: [Double]
    public let iterations: Int

    public init(
        workloadID: String,
        metric: PerformanceMetric,
        checksum: String,
        samples: [Double],
        iterations: Int
    ) {
        self.workloadID = workloadID
        self.metric = metric
        self.checksum = checksum
        self.samples = samples
        self.iterations = iterations
    }
}

public enum PerformanceRunnerError: Error, LocalizedError {
    case unknownWorkload(String)
    case invalidConfiguration(String)
    case childFailed(workload: String, status: Int32, stderr: String)
    case checksumMismatch(workload: String)
    case invalidChildOutput(workload: String, detail: String)
    case executablePathUnavailable

    public var errorDescription: String? {
        switch self {
        case .unknownWorkload(let id):
            return "Unknown workload '\(id)'."
        case .invalidConfiguration(let detail):
            return "Invalid measurement configuration: \(detail)"
        case .childFailed(let workload, let status, let stderr):
            let detail = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return "Measurement child for '\(workload)' exited with status \(status).\(detail.isEmpty ? "" : " \(detail)")"
        case .checksumMismatch(let workload):
            return "Workload '\(workload)' produced inconsistent checksums; the fixture or workload is not deterministic."
        case .invalidChildOutput(let workload, let detail):
            return "Could not decode child measurement for '\(workload)': \(detail)"
        case .executablePathUnavailable:
            return "Could not resolve the VelaProfiler executable path."
        }
    }
}

public enum PerformanceRunner {
    private static let targetInstructionsPerSample = 12_000_000.0
    private static let maximumIterationsPerSample = 100_000

    public static func measure(
        workloadIDs: [String],
        configuration: MeasurementConfiguration = MeasurementConfiguration()
    ) throws -> [WorkloadMeasurement] {
        guard configuration.samples >= 1 else {
            throw PerformanceRunnerError.invalidConfiguration("--samples must be at least 1")
        }
        guard configuration.processes >= 1 else {
            throw PerformanceRunnerError.invalidConfiguration("--processes must be at least 1")
        }
        if let iterations = configuration.iterations, iterations < 1 {
            throw PerformanceRunnerError.invalidConfiguration("--iterations must be at least 1")
        }

        var measurements: [WorkloadMeasurement] = []
        for workloadID in workloadIDs {
            guard WorkloadCatalog.descriptor(for: workloadID) != nil else {
                throw PerformanceRunnerError.unknownWorkload(workloadID)
            }

            var childResults: [ChildMeasurement] = []
            var sharedIterations = configuration.iterations
            for _ in 0..<configuration.processes {
                let result = try runChildProcess(
                    workloadID: workloadID,
                    samples: configuration.samples,
                    iterations: sharedIterations
                )
                if sharedIterations == nil {
                    sharedIterations = result.iterations
                }
                if let first = childResults.first {
                    guard result.metric == first.metric else {
                        throw PerformanceRunnerError.invalidChildOutput(
                            workload: workloadID,
                            detail: "child processes reported different metrics"
                        )
                    }
                    guard result.checksum == first.checksum else {
                        throw PerformanceRunnerError.checksumMismatch(workload: workloadID)
                    }
                }
                childResults.append(result)
            }

            guard let first = childResults.first else {
                throw PerformanceRunnerError.invalidChildOutput(
                    workload: workloadID,
                    detail: "no child measurements"
                )
            }
            let samples = childResults.flatMap(\.samples)
            measurements.append(
                WorkloadMeasurement(
                    workloadID: workloadID,
                    metric: first.metric,
                    checksum: first.checksum,
                    samples: samples,
                    median: PerformanceStatistics.median(samples),
                    mad: PerformanceStatistics.scaledMAD(samples),
                    min: PerformanceStatistics.minimum(samples),
                    iterations: first.iterations
                )
            )
        }
        return measurements
    }

    public static func measureInChild(
        workloadID: String,
        samples: Int,
        iterations fixedIterations: Int?
    ) throws -> ChildMeasurement {
        guard samples >= 1 else {
            throw PerformanceRunnerError.invalidConfiguration("--samples must be at least 1")
        }
        if let fixedIterations, fixedIterations < 1 {
            throw PerformanceRunnerError.invalidConfiguration("--iterations must be at least 1")
        }
        guard let workload = WorkloadCatalog.makeWorkload(id: workloadID) else {
            throw PerformanceRunnerError.unknownWorkload(workloadID)
        }

        let clock = PerformanceClock.detect()
        let expectedChecksum = workload.run()
        _ = perfBlackHole(expectedChecksum)

        // Populate lazy statics and allocator caches before calibration.
        for _ in 0..<2 {
            let checksum = workload.run()
            _ = perfBlackHole(checksum)
            guard checksum == expectedChecksum else {
                throw PerformanceRunnerError.checksumMismatch(workload: workloadID)
            }
        }

        let iterations: Int
        if let fixedIterations {
            iterations = fixedIterations
        } else {
            iterations = try calibrate(
                workload: workload,
                expectedChecksum: expectedChecksum,
                clock: clock
            )
        }

        // One untimed batch at the final iteration count.
        let warmup = measureBatch(
            workload: workload,
            iterations: iterations,
            clock: clock
        )
        guard warmup.xor == expectedXor(expectedChecksum, iterations: iterations) else {
            throw PerformanceRunnerError.checksumMismatch(workload: workloadID)
        }
        _ = perfBlackHole(warmup.xor)

        var samplesPerOperation: [Double] = []
        samplesPerOperation.reserveCapacity(samples)
        for _ in 0..<samples {
            let measured = measureBatch(
                workload: workload,
                iterations: iterations,
                clock: clock
            )
            guard measured.xor == expectedXor(expectedChecksum, iterations: iterations) else {
                throw PerformanceRunnerError.checksumMismatch(workload: workloadID)
            }
            _ = perfBlackHole(measured.xor)
            let normalized = Double(measured.delta) / Double(iterations)
            samplesPerOperation.append((normalized * 100.0).rounded() / 100.0)
        }

        return ChildMeasurement(
            workloadID: workloadID,
            metric: clock.metric,
            checksum: PerfChecksum.hex(of: expectedChecksum),
            samples: samplesPerOperation,
            iterations: iterations
        )
    }

    private struct BatchMeasurement {
        let delta: UInt64
        let xor: UInt64
    }

    private static func measureBatch(
        workload: Workload,
        iterations: Int,
        clock: PerformanceClock
    ) -> BatchMeasurement {
        let start = clock.read()
        var accumulator: UInt64 = 0
        for _ in 0..<iterations {
            accumulator ^= workload.run()
        }
        let end = clock.read()
        return BatchMeasurement(
            delta: end >= start ? end - start : 0,
            xor: accumulator
        )
    }

    private static func calibrate(
        workload: Workload,
        expectedChecksum: UInt64,
        clock: PerformanceClock
    ) throws -> Int {
        var batch = 1
        var perOperation = 1.0
        for _ in 0..<5 {
            let measured = measureBatch(workload: workload, iterations: batch, clock: clock)
            guard measured.xor == expectedXor(expectedChecksum, iterations: batch) else {
                throw PerformanceRunnerError.checksumMismatch(workload: workload.descriptor.id)
            }
            let delta = Double(max(measured.delta, 1))
            perOperation = delta / Double(batch)
            if delta >= 1_000_000 || batch >= maximumIterationsPerSample {
                break
            }
            let desired = Int(ceil(1_000_000.0 / max(perOperation, 1.0)))
            let next = min(maximumIterationsPerSample, max(batch + 1, desired))
            batch = next > batch ? next : min(maximumIterationsPerSample, batch * 10)
        }
        let desired = Int(ceil(targetInstructionsPerSample / max(perOperation, 1.0)))
        return min(maximumIterationsPerSample, max(1, desired))
    }

    private static func expectedXor(_ checksum: UInt64, iterations: Int) -> UInt64 {
        iterations % 2 == 0 ? 0 : checksum
    }

    private static func runChildProcess(
        workloadID: String,
        samples: Int,
        iterations: Int?
    ) throws -> ChildMeasurement {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: try currentExecutablePath())
        var arguments = [
            "_run-one",
            "--workload", workloadID,
            "--samples", String(samples),
        ]
        if let iterations {
            arguments.append(contentsOf: ["--iterations", String(iterations)])
        }
        process.arguments = arguments

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        process.standardInput = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            throw PerformanceRunnerError.childFailed(
                workload: workloadID,
                status: -1,
                stderr: error.localizedDescription
            )
        }

        let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let stderr = String(data: stderrData, encoding: .utf8) ?? ""
            throw PerformanceRunnerError.childFailed(
                workload: workloadID,
                status: process.terminationStatus,
                stderr: stderr
            )
        }

        do {
            return try JSONDecoder().decode(ChildMeasurement.self, from: stdoutData)
        } catch {
            let stderr = String(data: stderrData, encoding: .utf8) ?? ""
            throw PerformanceRunnerError.invalidChildOutput(
                workload: workloadID,
                detail: "\(error.localizedDescription) stderr=\(stderr)"
            )
        }
    }

    private static func currentExecutablePath() throws -> String {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        var size = UInt32(buffer.count)
        guard _NSGetExecutablePath(&buffer, &size) == 0 else {
            throw PerformanceRunnerError.executablePathUnavailable
        }
        return URL(fileURLWithPath: String(cString: buffer)).resolvingSymlinksInPath().path
    }
}

private extension PerfChecksum {
    static func hex(of value: UInt64) -> String {
        String(format: "fnv1a:%016llx", value)
    }
}
