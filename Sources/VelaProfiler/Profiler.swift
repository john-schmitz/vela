import Dispatch
import Foundation

struct ProfileReport: Codable, Equatable {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    let capturedAt: Date
    let benchmarks: [BenchmarkResult]

    init(capturedAt: Date = Date(), benchmarks: [BenchmarkResult]) {
        schemaVersion = Self.currentSchemaVersion
        self.capturedAt = capturedAt
        self.benchmarks = benchmarks
    }
}

struct BenchmarkResult: Codable, Equatable {
    let name: String
    let iterations: Int
    let samples: Int
    let medianNanoseconds: Double
    let minimumNanoseconds: Double
    let p90Nanoseconds: Double
    let checksum: UInt64
}

struct BenchmarkComparison: Equatable {
    let name: String
    let baselineNanoseconds: Double
    let currentNanoseconds: Double
    let change: Double
    let isRegression: Bool
}

enum ProfilerError: Error, CustomStringConvertible, Equatable {
    case invalidArguments(String)
    case invalidReport(String)
    case benchmarkSetChanged
    case incompatibleBenchmark(String)

    var description: String {
        switch self {
        case .invalidArguments(let message), .invalidReport(let message):
            return message
        case .benchmarkSetChanged:
            return "The benchmark set changed. Record a new baseline after intentionally adding, removing, or renaming a workload."
        case .incompatibleBenchmark(let name):
            return "Benchmark '\(name)' uses a different workload or iteration count. Record a new baseline after intentionally changing it."
        }
    }
}

enum RegressionChecker {
    static func compare(
        baseline: ProfileReport,
        current: ProfileReport,
        tolerance: Double
    ) throws -> [BenchmarkComparison] {
        guard baseline.schemaVersion == ProfileReport.currentSchemaVersion,
              current.schemaVersion == ProfileReport.currentSchemaVersion else {
            throw ProfilerError.invalidReport("Unsupported profiler report schema. Record both reports with this version of VelaProfiler.")
        }
        guard tolerance.isFinite, tolerance >= 0 else {
            throw ProfilerError.invalidArguments("Tolerance must be a finite, non-negative number.")
        }

        let baselineByName = Dictionary(
            baseline.benchmarks.map { ($0.name, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let currentByName = Dictionary(
            current.benchmarks.map { ($0.name, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        guard baselineByName.count == baseline.benchmarks.count,
              currentByName.count == current.benchmarks.count else {
            throw ProfilerError.invalidReport("Profiler reports cannot contain duplicate benchmark names.")
        }
        guard Set(baselineByName.keys) == Set(currentByName.keys) else {
            throw ProfilerError.benchmarkSetChanged
        }

        return try baseline.benchmarks.map { reference in
            guard let candidate = currentByName[reference.name] else {
                throw ProfilerError.benchmarkSetChanged
            }
            guard reference.iterations == candidate.iterations,
                  reference.checksum == candidate.checksum,
                  reference.medianNanoseconds.isFinite,
                  candidate.medianNanoseconds.isFinite,
                  reference.medianNanoseconds >= 0,
                  candidate.medianNanoseconds >= 0 else {
                throw ProfilerError.incompatibleBenchmark(reference.name)
            }

            let change: Double
            if reference.medianNanoseconds == 0 {
                change = candidate.medianNanoseconds == 0 ? 0 : .infinity
            } else {
                change = candidate.medianNanoseconds / reference.medianNanoseconds - 1
            }
            return BenchmarkComparison(
                name: reference.name,
                baselineNanoseconds: reference.medianNanoseconds,
                currentNanoseconds: candidate.medianNanoseconds,
                change: change,
                isRegression: change > tolerance
            )
        }
    }
}

enum Statistics {
    static func median(_ values: [Double]) -> Double {
        precondition(!values.isEmpty)
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[middle - 1] + sorted[middle]) / 2
        }
        return sorted[middle]
    }

    static func p90(_ values: [Double]) -> Double {
        precondition(!values.isEmpty)
        let sorted = values.sorted()
        let rank = Int((Double(sorted.count) * 0.9).rounded(.up))
        return sorted[max(0, rank - 1)]
    }
}

struct ProfilerRunner {
    let samples: Int
    let iterations: Int

    func run(workloads: [Workload] = CoreWorkloads.all) -> ProfileReport {
        ProfileReport(benchmarks: workloads.map(measure))
    }

    private func measure(_ workload: Workload) -> BenchmarkResult {
        // Warm up lazy initializers, caches, and the dynamic linker before collecting samples.
        var checksum: UInt64 = 0
        for _ in 0..<3 {
            checksum = workload.run()
        }

        var timings: [Double] = []
        timings.reserveCapacity(samples)
        var timingChecksum: UInt64 = 0
        for _ in 0..<samples {
            let start = DispatchTime.now().uptimeNanoseconds
            for _ in 0..<iterations {
                timingChecksum &+= workload.run()
            }
            let elapsed = DispatchTime.now().uptimeNanoseconds - start
            timings.append(Double(elapsed))
        }
        withExtendedLifetime(timingChecksum) {}
        return BenchmarkResult(
            name: workload.name,
            iterations: iterations,
            samples: samples,
            medianNanoseconds: Statistics.median(timings),
            minimumNanoseconds: timings.min() ?? 0,
            p90Nanoseconds: Statistics.p90(timings),
            checksum: checksum
        )
    }
}

enum ReportIO {
    static func write(_ report: ProfileReport, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(report)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: url, options: .atomic)
    }

    static func read(from url: URL) throws -> ProfileReport {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(ProfileReport.self, from: Data(contentsOf: url))
    }
}
