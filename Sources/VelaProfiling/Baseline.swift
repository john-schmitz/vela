import Darwin
import Foundation

public enum BuildInfo {
    public static var configuration: String {
        #if DEBUG
        return "debug"
        #else
        return _isDebugAssertConfiguration() ? "debug" : "release"
        #endif
    }

    public static var swiftMinorVersion: String {
        if let override = ProcessInfo.processInfo.environment["VELA_SWIFT_VERSION"],
           !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return override
        }
        #if compiler(>=6.2)
        return "6.2"
        #elseif compiler(>=6.1)
        return "6.1"
        #elseif compiler(>=6.0)
        return "6.0"
        #elseif compiler(>=5.10)
        return "5.10"
        #elseif compiler(>=5.9)
        return "5.9"
        #else
        return "unknown"
        #endif
    }

    public static var architecture: String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x86_64"
        #else
        return "unknown"
        #endif
    }
}

public struct PerformanceEnvironment: Codable, Equatable, Sendable {
    public let platform: String
    public let architecture: String
    public let swiftVersion: String
    public let buildConfiguration: String
    public let osVersion: String
    public let osBuild: String?
    public let chip: String?
    public let translated: Bool

    public init(
        platform: String,
        architecture: String,
        swiftVersion: String,
        buildConfiguration: String,
        osVersion: String,
        osBuild: String?,
        chip: String?,
        translated: Bool
    ) {
        self.platform = platform
        self.architecture = architecture
        self.swiftVersion = swiftVersion
        self.buildConfiguration = buildConfiguration
        self.osVersion = osVersion
        self.osBuild = osBuild
        self.chip = chip
        self.translated = translated
    }

    public static func current() -> PerformanceEnvironment {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let osVersion = "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
        return PerformanceEnvironment(
            platform: "macos",
            architecture: BuildInfo.architecture,
            swiftVersion: BuildInfo.swiftMinorVersion,
            buildConfiguration: BuildInfo.configuration,
            osVersion: osVersion,
            osBuild: sysctlString("kern.osversion"),
            chip: sysctlString("machdep.cpu.brand_string"),
            translated: sysctlInt("sysctl.proc_translated") == 1
        )
    }

    /// Compatibility for baseline comparison. Patch-level OS and compiler upgrades stay
    /// compatible; architecture, toolchain minor, build configuration, and the metric must match.
    public func isCompatible(with other: PerformanceEnvironment) -> Bool {
        platform == other.platform
            && architecture == other.architecture
            && swiftVersion == other.swiftVersion
            && buildConfiguration == other.buildConfiguration
            && translated == other.translated
    }

    public static var defaultBaselineRelativePath: String {
        "Perf/baselines/macos-\(BuildInfo.architecture)-swift\(BuildInfo.swiftMinorVersion).json"
    }
}

private func sysctlString(_ name: String) -> String? {
    var size = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
    var buffer = [CChar](repeating: 0, count: size)
    guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
    return String(cString: buffer)
}

private func sysctlInt(_ name: String) -> Int32? {
    var value: Int32 = 0
    var size = MemoryLayout<Int32>.size
    guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
    return value
}

public struct WorkloadMeasurement: Codable, Equatable, Sendable {
    public let workloadID: String
    public let metric: PerformanceMetric
    public let checksum: String
    public let samples: [Double]
    public let median: Double
    public let mad: Double
    public let min: Double
    public let iterations: Int

    public init(
        workloadID: String,
        metric: PerformanceMetric,
        checksum: String,
        samples: [Double],
        median: Double,
        mad: Double,
        min: Double,
        iterations: Int
    ) {
        self.workloadID = workloadID
        self.metric = metric
        self.checksum = checksum
        self.samples = samples
        self.median = median
        self.mad = mad
        self.min = min
        self.iterations = iterations
    }
}

public struct BaselineWorkload: Codable, Equatable, Sendable {
    public let checksum: String
    public let samples: [Double]
    public let median: Double
    public let mad: Double
    public let thresholdPct: Double
    public let absoluteFloor: Double

    public init(
        checksum: String,
        samples: [Double],
        median: Double,
        mad: Double,
        thresholdPct: Double,
        absoluteFloor: Double
    ) {
        self.checksum = checksum
        self.samples = samples
        self.median = median
        self.mad = mad
        self.thresholdPct = thresholdPct
        self.absoluteFloor = absoluteFloor
    }
}

public struct PerformanceBaseline: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1
    public static let currentWorkloadVersion = 1
    public static let maxDispersion = 0.05

    public let schemaVersion: Int
    public let workloadVersion: Int
    public let environment: PerformanceEnvironment
    public let metric: PerformanceMetric
    public let recordedAt: String
    public let workloads: [String: BaselineWorkload]

    public init(
        schemaVersion: Int = PerformanceBaseline.currentSchemaVersion,
        workloadVersion: Int = PerformanceBaseline.currentWorkloadVersion,
        environment: PerformanceEnvironment,
        metric: PerformanceMetric,
        recordedAt: String,
        workloads: [String: BaselineWorkload]
    ) {
        self.schemaVersion = schemaVersion
        self.workloadVersion = workloadVersion
        self.environment = environment
        self.metric = metric
        self.recordedAt = recordedAt
        self.workloads = workloads
    }

    public func isCompatible(
        with environment: PerformanceEnvironment,
        metric: PerformanceMetric
    ) -> Bool {
        schemaVersion == Self.currentSchemaVersion
            && self.environment.isCompatible(with: environment)
            && self.metric == metric
    }

    public static func load(from url: URL) throws -> PerformanceBaseline {
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(PerformanceBaseline.self, from: data)
    }

    public func save(to url: URL) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var data = try encoder.encode(self)
        data.append(0x0A)
        try data.write(to: url, options: .atomic)
    }
}

public enum ComparisonStatus: String, Codable, Equatable, Sendable {
    case ok
    case watch
    case improved
    case new
    case unstable
    case regression
    case checksumMismatch = "checksum_mismatch"

    public var isFailure: Bool {
        self == .regression || self == .checksumMismatch
    }
}

public struct WorkloadComparison: Codable, Equatable, Sendable {
    public let workloadID: String
    public let status: ComparisonStatus
    public let currentMedian: Double
    public let baselineMedian: Double?
    public let delta: Double?
    public let ratio: Double?
    public let pValue: Double?
    public let thresholdPct: Double?
    public let absoluteFloor: Double?
    public let message: String?

    public init(
        workloadID: String,
        status: ComparisonStatus,
        currentMedian: Double,
        baselineMedian: Double?,
        delta: Double?,
        ratio: Double?,
        pValue: Double?,
        thresholdPct: Double?,
        absoluteFloor: Double?,
        message: String?
    ) {
        self.workloadID = workloadID
        self.status = status
        self.currentMedian = currentMedian
        self.baselineMedian = baselineMedian
        self.delta = delta
        self.ratio = ratio
        self.pValue = pValue
        self.thresholdPct = thresholdPct
        self.absoluteFloor = absoluteFloor
        self.message = message
    }

    public func replacing(status: ComparisonStatus, message: String?) -> WorkloadComparison {
        WorkloadComparison(
            workloadID: workloadID,
            status: status,
            currentMedian: currentMedian,
            baselineMedian: baselineMedian,
            delta: delta,
            ratio: ratio,
            pValue: pValue,
            thresholdPct: thresholdPct,
            absoluteFloor: absoluteFloor,
            message: message
        )
    }
}

public enum PerformanceComparison {
    public static func compare(
        measurement: WorkloadMeasurement,
        baseline: BaselineWorkload?,
        compatible: Bool = true,
        thresholdPct: Double? = nil,
        absoluteFloor: Double? = nil
    ) -> WorkloadComparison {
        guard compatible, let baseline else {
            return WorkloadComparison(
                workloadID: measurement.workloadID,
                status: .new,
                currentMedian: measurement.median,
                baselineMedian: nil,
                delta: nil,
                ratio: nil,
                pValue: nil,
                thresholdPct: thresholdPct,
                absoluteFloor: absoluteFloor,
                message: compatible ? "no baseline entry for workload" : "baseline environment does not match"
            )
        }

        if measurement.checksum != baseline.checksum {
            return WorkloadComparison(
                workloadID: measurement.workloadID,
                status: .checksumMismatch,
                currentMedian: measurement.median,
                baselineMedian: baseline.median,
                delta: nil,
                ratio: nil,
                pValue: nil,
                thresholdPct: thresholdPct ?? baseline.thresholdPct,
                absoluteFloor: absoluteFloor ?? baseline.absoluteFloor,
                message: "workload outputs changed (baseline \(baseline.checksum), current \(measurement.checksum)); refresh the baseline deliberately"
            )
        }

        let effectiveThresholdPct = thresholdPct ?? baseline.thresholdPct
        let effectiveFloor = absoluteFloor ?? baseline.absoluteFloor

        guard baseline.median > 0, measurement.median > 0 else {
            return WorkloadComparison(
                workloadID: measurement.workloadID,
                status: .unstable,
                currentMedian: measurement.median,
                baselineMedian: baseline.median,
                delta: nil,
                ratio: nil,
                pValue: nil,
                thresholdPct: effectiveThresholdPct,
                absoluteFloor: effectiveFloor,
                message: "non-positive median measurement"
            )
        }

        let baselineDispersion = baseline.mad / baseline.median
        let currentDispersion = measurement.mad / measurement.median
        let delta = measurement.median - baseline.median
        let ratio = measurement.median / baseline.median
        let effectThreshold = max((effectiveThresholdPct / 100.0) * baseline.median, effectiveFloor)
        let pValue = PerformanceStatistics.mannWhitneyGreaterPValue(
            current: measurement.samples,
            baseline: baseline.samples
        )

        if baselineDispersion > PerformanceBaseline.maxDispersion
            || currentDispersion > PerformanceBaseline.maxDispersion {
            let worst = max(baselineDispersion, currentDispersion) * 100.0
            let message = String(
                format: "measurement dispersion %.1f%% exceeds %.1f%% (baseline %.1f%%, current %.1f%%)",
                worst,
                PerformanceBaseline.maxDispersion * 100.0,
                baselineDispersion * 100.0,
                currentDispersion * 100.0
            )
            return WorkloadComparison(
                workloadID: measurement.workloadID,
                status: .unstable,
                currentMedian: measurement.median,
                baselineMedian: baseline.median,
                delta: delta,
                ratio: ratio,
                pValue: pValue,
                thresholdPct: effectiveThresholdPct,
                absoluteFloor: effectiveFloor,
                message: message
            )
        }

        let threshold = max(effectThreshold, 0)
        let significantRegression = delta >= threshold && pValue < 0.01
        if significantRegression {
            let percent = (ratio - 1.0) * 100.0
            let message = String(
                format: "+%.1f%% exceeds +%.1f%% threshold (p=%.4f, +%.1f units)",
                percent,
                effectiveThresholdPct,
                pValue,
                delta
            )
            return WorkloadComparison(
                workloadID: measurement.workloadID,
                status: .regression,
                currentMedian: measurement.median,
                baselineMedian: baseline.median,
                delta: delta,
                ratio: ratio,
                pValue: pValue,
                thresholdPct: effectiveThresholdPct,
                absoluteFloor: effectiveFloor,
                message: message
            )
        }

        if ratio <= 0.92 || (delta <= -threshold && pValue < 0.01) {
            return WorkloadComparison(
                workloadID: measurement.workloadID,
                status: .improved,
                currentMedian: measurement.median,
                baselineMedian: baseline.median,
                delta: delta,
                ratio: ratio,
                pValue: pValue,
                thresholdPct: effectiveThresholdPct,
                absoluteFloor: effectiveFloor,
                message: String(format: "%.1f%% faster", (1.0 - ratio) * 100.0)
            )
        }

        let practicalWatchDelta = max(effectiveFloor, 0.01 * baseline.median)
        if ratio >= 1.0 + effectiveThresholdPct / 200.0
            || (pValue < 0.05 && delta >= practicalWatchDelta) {
            let percent = (ratio - 1.0) * 100.0
            return WorkloadComparison(
                workloadID: measurement.workloadID,
                status: .watch,
                currentMedian: measurement.median,
                baselineMedian: baseline.median,
                delta: delta,
                ratio: ratio,
                pValue: pValue,
                thresholdPct: effectiveThresholdPct,
                absoluteFloor: effectiveFloor,
                message: String(format: "%+.1f%% below regression threshold", percent)
            )
        }

        return WorkloadComparison(
            workloadID: measurement.workloadID,
            status: .ok,
            currentMedian: measurement.median,
            baselineMedian: baseline.median,
            delta: delta,
            ratio: ratio,
            pValue: pValue,
            thresholdPct: effectiveThresholdPct,
            absoluteFloor: effectiveFloor,
            message: nil
        )
    }
}
