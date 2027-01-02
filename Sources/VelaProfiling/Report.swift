import Foundation

public enum OutputFormat: String, Sendable {
    case text
    case json
}

public struct MeasurementsDocument: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let workloadVersion: Int
    public let recordedAt: String
    public let environment: PerformanceEnvironment
    public let metric: PerformanceMetric
    public let samplesPerProcess: Int
    public let processCount: Int
    public let measurements: [WorkloadMeasurement]

    public init(
        schemaVersion: Int = PerformanceBaseline.currentSchemaVersion,
        workloadVersion: Int = PerformanceBaseline.currentWorkloadVersion,
        recordedAt: String,
        environment: PerformanceEnvironment,
        metric: PerformanceMetric,
        samplesPerProcess: Int,
        processCount: Int,
        measurements: [WorkloadMeasurement]
    ) {
        self.schemaVersion = schemaVersion
        self.workloadVersion = workloadVersion
        self.recordedAt = recordedAt
        self.environment = environment
        self.metric = metric
        self.samplesPerProcess = samplesPerProcess
        self.processCount = processCount
        self.measurements = measurements
    }
}

public struct CheckSummary: Codable, Equatable, Sendable {
    public let total: Int
    public let ok: Int
    public let watch: Int
    public let improved: Int
    public let new: Int
    public let unstable: Int
    public let regression: Int
    public let checksumMismatch: Int

    public init(comparisons: [WorkloadComparison]) {
        total = comparisons.count
        var ok = 0
        var watch = 0
        var improved = 0
        var new = 0
        var unstable = 0
        var regression = 0
        var checksumMismatch = 0
        for comparison in comparisons {
            switch comparison.status {
            case .ok: ok += 1
            case .watch: watch += 1
            case .improved: improved += 1
            case .new: new += 1
            case .unstable: unstable += 1
            case .regression: regression += 1
            case .checksumMismatch: checksumMismatch += 1
            }
        }
        self.ok = ok
        self.watch = watch
        self.improved = improved
        self.new = new
        self.unstable = unstable
        self.regression = regression
        self.checksumMismatch = checksumMismatch
    }

    public func exitCode(requireBaseline: Bool) -> Int32 {
        if regression > 0 || checksumMismatch > 0 { return 1 }
        if unstable > 0 { return 2 }
        if requireBaseline && new > 0 { return 2 }
        return 0
    }
}

public struct CheckReport: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let workloadVersion: Int
    public let recordedAt: String
    public let environment: PerformanceEnvironment
    public let metric: PerformanceMetric
    public let baselinePath: String?
    public let baselineMatched: Bool
    public let requireBaseline: Bool
    public let samplesPerProcess: Int
    public let processCount: Int
    public let results: [WorkloadComparison]
    public let summary: CheckSummary

    public init(
        schemaVersion: Int = PerformanceBaseline.currentSchemaVersion,
        workloadVersion: Int = PerformanceBaseline.currentWorkloadVersion,
        recordedAt: String,
        environment: PerformanceEnvironment,
        metric: PerformanceMetric,
        baselinePath: String?,
        baselineMatched: Bool,
        requireBaseline: Bool,
        samplesPerProcess: Int,
        processCount: Int,
        results: [WorkloadComparison]
    ) {
        self.schemaVersion = schemaVersion
        self.workloadVersion = workloadVersion
        self.recordedAt = recordedAt
        self.environment = environment
        self.metric = metric
        self.baselinePath = baselinePath
        self.baselineMatched = baselineMatched
        self.requireBaseline = requireBaseline
        self.samplesPerProcess = samplesPerProcess
        self.processCount = processCount
        self.results = results
        self.summary = CheckSummary(comparisons: results)
    }
}

public enum ReportRenderer {
    private static let workloadWidth = 32

    public static func encodeJSON<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var data = try encoder.encode(value)
        data.append(0x0A)
        return data
    }

    public static func renderList(_ descriptors: [WorkloadDescriptor]) -> String {
        var lines: [String] = []
        lines.append("\(pad("WORKLOAD", workloadWidth))  \(pad("THRESHOLD", 9, right: true))  \(pad("FLOOR", 9, right: true))  SUMMARY")
        for descriptor in descriptors {
            let threshold = String(format: "%.0f%%", descriptor.thresholdPct)
            let floor = formatNumber(descriptor.absoluteFloor)
            lines.append(
                "\(pad(descriptor.id, workloadWidth))  \(pad(threshold, 9, right: true))  \(pad(floor, 9, right: true))  \(descriptor.summary)"
            )
        }
        return lines.joined(separator: "\n")
    }

    public static func renderRun(_ document: MeasurementsDocument, format: OutputFormat) -> String {
        switch format {
        case .json:
            do {
                return String(decoding: try encodeJSON(document), as: UTF8.self)
            } catch {
                return "{\"error\":\"\(error.localizedDescription)\"}\n"
            }
        case .text:
            var lines: [String] = []
            lines.append(
                "VelaProfiler run (\(document.environment.buildConfiguration), \(document.environment.architecture), Swift \(document.environment.swiftVersion), macOS \(document.environment.osVersion))"
            )
            lines.append(
                "metric: \(document.metric.label) (\(document.samplesPerProcess) samples x \(document.processCount) processes)"
            )
            lines.append("")
            lines.append(
                "\(pad("WORKLOAD", workloadWidth))  \(pad("MEDIAN", 12, right: true))  \(pad("MIN", 12, right: true))  \(pad("MAD", 10, right: true))  \(pad("SAMPLES", 7, right: true))  CHECKSUM"
            )
            for measurement in document.measurements {
                lines.append(
                    "\(pad(measurement.workloadID, workloadWidth))  \(pad(formatNumber(measurement.median), 12, right: true))  \(pad(formatNumber(measurement.min), 12, right: true))  \(pad(formatNumber(measurement.mad), 10, right: true))  \(pad(String(measurement.samples.count), 7, right: true))  \(shortChecksum(measurement.checksum))"
                )
            }
            lines.append("")
            lines.append("\(document.measurements.count) workloads measured.")
            return lines.joined(separator: "\n")
        }
    }

    public static func renderCheck(_ report: CheckReport, format: OutputFormat) -> String {
        switch format {
        case .json:
            do {
                return String(decoding: try encodeJSON(report), as: UTF8.self)
            } catch {
                return "{\"error\":\"\(error.localizedDescription)\"}\n"
            }
        case .text:
            var lines: [String] = []
            lines.append(
                "Vela performance check (\(report.environment.buildConfiguration), \(report.environment.architecture), Swift \(report.environment.swiftVersion), macOS \(report.environment.osVersion))"
            )
            let baselineText = report.baselinePath ?? "(none)"
            lines.append("baseline: \(baselineText)\(report.baselineMatched ? " (matched)" : " (not matched)")")
            lines.append(
                "metric: \(report.metric.label) (\(report.samplesPerProcess) samples x \(report.processCount) processes)"
            )
            lines.append("")
            lines.append(
                "\(pad("WORKLOAD", workloadWidth))  \(pad("MEDIAN", 12, right: true))  \(pad("BASELINE", 12, right: true))  \(pad("DELTA", 9, right: true))  \(pad("LIMIT", 7, right: true))  STATUS"
            )
            for result in report.results {
                let median = formatNumber(result.currentMedian)
                let baseline = result.baselineMedian.map(formatNumber) ?? "-"
                let delta: String
                if let ratio = result.ratio {
                    delta = String(format: "%+.1f%%", (ratio - 1.0) * 100.0)
                } else {
                    delta = "-"
                }
                let limit = result.thresholdPct.map { String(format: "+%.0f%%", $0) } ?? "-"
                lines.append(
                    "\(pad(result.workloadID, workloadWidth))  \(pad(median, 12, right: true))  \(pad(baseline, 12, right: true))  \(pad(delta, 9, right: true))  \(pad(limit, 7, right: true))  \(statusLabel(result.status))"
                )
            }
            lines.append("")
            let summary = report.summary
            lines.append(
                "Summary: \(summary.ok) ok, \(summary.watch) watch, \(summary.improved) improved, \(summary.new) new, \(summary.unstable) unstable, \(summary.regression) regression, \(summary.checksumMismatch) checksum mismatch."
            )
            for result in report.results {
                guard let message = result.message else { continue }
                guard result.status != .ok && result.status != .improved else { continue }
                lines.append("  \(result.workloadID): \(statusLabel(result.status)) - \(message)")
            }
            if summary.exitCode(requireBaseline: report.requireBaseline) != 0 {
                lines.append("")
                lines.append("Gate failed (exit \(summary.exitCode(requireBaseline: report.requireBaseline))).")
            } else {
                lines.append("Gate passed.")
            }
            return lines.joined(separator: "\n")
        }
    }

    public static func renderComparisons(_ comparisons: [WorkloadComparison], title: String) -> String {
        var lines: [String] = [title, ""]
        lines.append(
            "\(pad("WORKLOAD", workloadWidth))  \(pad("MEDIAN", 12, right: true))  \(pad("BASELINE", 12, right: true))  \(pad("DELTA", 9, right: true))  STATUS"
        )
        for result in comparisons {
            let median = formatNumber(result.currentMedian)
            let baseline = result.baselineMedian.map(formatNumber) ?? "-"
            let delta: String
            if let ratio = result.ratio {
                delta = String(format: "%+.1f%%", (ratio - 1.0) * 100.0)
            } else {
                delta = "-"
            }
            lines.append(
                "\(pad(result.workloadID, workloadWidth))  \(pad(median, 12, right: true))  \(pad(baseline, 12, right: true))  \(pad(delta, 9, right: true))  \(statusLabel(result.status))"
            )
        }
        let summary = CheckSummary(comparisons: comparisons)
        lines.append("")
        lines.append(
            "Summary: \(summary.ok) ok, \(summary.watch) watch, \(summary.improved) improved, \(summary.new) new, \(summary.unstable) unstable, \(summary.regression) regression, \(summary.checksumMismatch) checksum mismatch."
        )
        return lines.joined(separator: "\n")
    }

    public static func statusLabel(_ status: ComparisonStatus) -> String {
        switch status {
        case .ok: return "ok"
        case .watch: return "watch"
        case .improved: return "improved"
        case .new: return "NEW"
        case .unstable: return "UNSTABLE"
        case .regression: return "REGRESSION"
        case .checksumMismatch: return "CHECKSUM_MISMATCH"
        }
    }

    public static func formatNumber(_ value: Double) -> String {
        guard value.isFinite else { return "n/a" }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        let magnitude = abs(value)
        formatter.maximumFractionDigits = magnitude < 100 ? 2 : (magnitude < 1_000 ? 1 : 0)
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.1f", value)
    }

    public static func shortChecksum(_ checksum: String) -> String {
        checksum.count <= 20 ? checksum : String(checksum.prefix(20)) + "…"
    }

    private static func pad(_ text: String, _ width: Int, right: Bool = false) -> String {
        if text.count >= width { return text }
        let padding = String(repeating: " ", count: width - text.count)
        return right ? padding + text : text + padding
    }
}

public enum Timestamp {
    public static func now() -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: Date())
    }
}
