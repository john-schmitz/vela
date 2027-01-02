import Darwin
import Foundation
import VelaProfiling

private let profilerVersion = "1.0"

private enum CLIError: Error {
    case usage(String)
    case runtime(String)

    var exitCode: Int32 {
        switch self {
        case .usage, .runtime:
            return 2
        }
    }

    var message: String {
        switch self {
        case .usage(let message), .runtime(let message):
            return message
        }
    }
}

private struct ParsedOptions {
    var values: [String: String] = [:]
    var flags: Set<String> = []

    init(_ arguments: [String], valueOptions: Set<String>, flagOptions: Set<String>) throws {
        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            if argument.hasPrefix("--"), let equals = argument.firstIndex(of: "=") {
                let name = String(argument[..<equals])
                let value = String(argument[argument.index(after: equals)...])
                guard valueOptions.contains(name) else {
                    throw CLIError.usage("Unknown option '\(name)'.")
                }
                values[name] = value
                index += 1
                continue
            }
            if valueOptions.contains(argument) {
                guard index + 1 < arguments.count else {
                    throw CLIError.usage("Option '\(argument)' requires a value.")
                }
                values[argument] = arguments[index + 1]
                index += 2
                continue
            }
            if flagOptions.contains(argument) {
                flags.insert(argument)
                index += 1
                continue
            }
            throw CLIError.usage("Unexpected argument '\(argument)'.")
        }
    }

    func value(_ name: String) -> String? { values[name] }
    func has(_ name: String) -> Bool { flags.contains(name) }
}

private let measurementValueOptions: Set<String> = [
    "--filter", "--samples", "--processes", "--iterations",
]
private let measurementFlagOptions: Set<String> = []

private func printUsage() {
    let text = """
    VelaProfiler - deterministic performance regression profiler for Vela

    USAGE
      VelaProfiler <command> [options]

    COMMANDS
      list
          List available workloads and their thresholds.

      run [--filter TEXT] [--samples N] [--processes N] [--iterations auto|N]
          [--format text|json] [--output PATH]
          Measure workloads without a baseline.

      check [--baseline PATH] [--require-baseline]
          [--filter TEXT] [--samples N] [--processes N] [--iterations auto|N]
          [--format text|json] [--output PATH]
          Measure workloads, compare with a baseline, and fail on a confirmed
          regression or checksum mismatch. Exit codes: 0 pass, 1 regression or
          checksum change, 2 unstable/environment/usage error.

      record [--baseline PATH] [--filter TEXT]
          [--samples N] [--processes N] [--iterations auto|N]
          [--force] [--allow-debug]
          Measure workloads and write a baseline JSON file. Refuses to bless a
          checksum change or a workload more than 25% slower unless --force is passed.

      compare --baseline OLD.json --current NEW.json
          Compare two recorded baseline files.

      --version
          Print the profiler version.

    NOTES
      Default baseline path: \(PerformanceEnvironment.defaultBaselineRelativePath)
      Defaults: 3 isolated processes x 7 samples, automatic iteration calibration.
      Measurements use retired process CPU instructions when available; the metric
      is recorded in every baseline and mismatched environments are reported as NEW
      unless --require-baseline is passed.
    """
    print(text)
}

private func parseFormat(_ raw: String?) throws -> OutputFormat {
    guard let raw else { return .text }
    guard let format = OutputFormat(rawValue: raw.lowercased()) else {
        throw CLIError.usage("--format must be 'text' or 'json'.")
    }
    return format
}

private func parseMeasurementConfiguration(_ options: ParsedOptions) throws -> MeasurementConfiguration {
    let samples = options.value("--samples").flatMap(Int.init) ?? 7
    let processes = options.value("--processes").flatMap(Int.init) ?? 3
    let iterations: Int?
    if let rawIterations = options.value("--iterations") {
        if rawIterations.lowercased() == "auto" {
            iterations = nil
        } else {
            guard let value = Int(rawIterations), value >= 1 else {
                throw CLIError.usage("--iterations must be 'auto' or a positive integer.")
            }
            iterations = value
        }
    } else {
        iterations = nil
    }
    guard samples >= 1 else {
        throw CLIError.usage("--samples must be at least 1.")
    }
    guard processes >= 1 else {
        throw CLIError.usage("--processes must be at least 1.")
    }
    return MeasurementConfiguration(samples: samples, processes: processes, iterations: iterations)
}

private func selectedWorkloads(filter: String?) throws -> [WorkloadDescriptor] {
    let descriptors = WorkloadCatalog.descriptors(matching: filter)
    guard !descriptors.isEmpty else {
        throw CLIError.usage("No workloads matched filter '\(filter ?? "")'.")
    }
    return descriptors
}

private func writeStdout(_ text: String, appendNewline: Bool = false) {
    var output = text
    if appendNewline, !output.hasSuffix("\n") {
        output.append("\n")
    }
    FileHandle.standardOutput.write(Data(output.utf8))
}

private func writeStderr(_ text: String) {
    var output = text
    if !output.hasSuffix("\n") { output.append("\n") }
    FileHandle.standardError.write(Data(output.utf8))
}

private func writeJSON<T: Encodable>(_ value: T, to path: String) throws {
    let url = URL(fileURLWithPath: path)
    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    let data = try ReportRenderer.encodeJSON(value)
    try data.write(to: url, options: .atomic)
}

private func compare(
    measurements: [WorkloadMeasurement],
    baseline: PerformanceBaseline?,
    compatible: Bool
) -> [WorkloadComparison] {
    measurements.map { measurement in
        let descriptor = WorkloadCatalog.descriptor(for: measurement.workloadID)
        let baselineEntry = compatible ? baseline?.workloads[measurement.workloadID] : nil
        return PerformanceComparison.compare(
            measurement: measurement,
            baseline: baselineEntry,
            compatible: compatible,
            thresholdPct: descriptor?.thresholdPct,
            absoluteFloor: descriptor?.absoluteFloor
        )
    }
}

private func compareSingle(
    _ measurement: WorkloadMeasurement,
    baseline: PerformanceBaseline?,
    compatible: Bool
) -> WorkloadComparison {
    compare(measurements: [measurement], baseline: baseline, compatible: compatible)[0]
}

private func commandList(_ arguments: [String]) throws -> Int32 {
    let options = try ParsedOptions(arguments, valueOptions: [], flagOptions: [])
    _ = options
    writeStdout(ReportRenderer.renderList(WorkloadCatalog.all), appendNewline: true)
    return 0
}

private func commandRun(_ arguments: [String]) throws -> Int32 {
    let options = try ParsedOptions(
        arguments,
        valueOptions: measurementValueOptions.union(["--format", "--output"]),
        flagOptions: []
    )
    let format = try parseFormat(options.value("--format"))
    let configuration = try parseMeasurementConfiguration(options)
    let descriptors = try selectedWorkloads(filter: options.value("--filter"))
    let metric = PerformanceClock.detect().metric
    let environment = PerformanceEnvironment.current()
    let measurements = try PerformanceRunner.measure(
        workloadIDs: descriptors.map(\.id),
        configuration: configuration
    )
    let document = MeasurementsDocument(
        recordedAt: Timestamp.now(),
        environment: environment,
        metric: measurements.first?.metric ?? metric,
        samplesPerProcess: configuration.samples,
        processCount: configuration.processes,
        measurements: measurements
    )
    if let outputPath = options.value("--output") {
        try writeJSON(document, to: outputPath)
    }
    writeStdout(ReportRenderer.renderRun(document, format: format), appendNewline: format == .text)
    return 0
}

private func commandCheck(_ arguments: [String]) throws -> Int32 {
    let options = try ParsedOptions(
        arguments,
        valueOptions: measurementValueOptions.union(["--baseline", "--format", "--output"]),
        flagOptions: ["--require-baseline"]
    )
    let format = try parseFormat(options.value("--format"))
    let configuration = try parseMeasurementConfiguration(options)
    let descriptors = try selectedWorkloads(filter: options.value("--filter"))
    let requireBaseline = options.has("--require-baseline")
    let baselinePath = options.value("--baseline") ?? PerformanceEnvironment.defaultBaselineRelativePath
    let baselineURL = URL(fileURLWithPath: baselinePath)
    let environment = PerformanceEnvironment.current()
    let metric = PerformanceClock.detect().metric

    let fileExists = FileManager.default.fileExists(atPath: baselinePath)
    var baseline: PerformanceBaseline?
    var loadError: Error?
    if fileExists {
        do {
            baseline = try PerformanceBaseline.load(from: baselineURL)
        } catch {
            loadError = error
        }
    }
    let compatible = baseline?.isCompatible(with: environment, metric: metric) ?? false
    if requireBaseline && !compatible {
        let reason: String
        if let loadError {
            reason = "could not load baseline '\(baselinePath)': \(loadError.localizedDescription)"
        } else if baseline == nil {
            reason = "baseline not found at '\(baselinePath)'"
        } else {
            reason = "baseline '\(baselinePath)' does not match this environment or metric"
        }
        throw CLIError.runtime("--require-baseline: \(reason)")
    }
    if loadError != nil, !requireBaseline {
        writeStderr("note: could not load baseline '\(baselinePath)'; reporting measurements as NEW.")
        baseline = nil
    } else if !fileExists, !requireBaseline {
        writeStderr("note: no baseline at '\(baselinePath)'; reporting measurements as NEW.")
    }

    let measurements = try PerformanceRunner.measure(
        workloadIDs: descriptors.map(\.id),
        configuration: configuration
    )
    var comparisons = compare(
        measurements: measurements,
        baseline: baseline,
        compatible: compatible
    )

    let flaggedIDs = comparisons.filter { $0.status == .regression }.map(\.workloadID)
    if !flaggedIDs.isEmpty {
        let confirmation = try PerformanceRunner.measure(
            workloadIDs: flaggedIDs,
            configuration: configuration
        )
        let confirmationByID = Dictionary(
            uniqueKeysWithValues: confirmation.map { ($0.workloadID, $0) }
        )
        for (index, comparison) in comparisons.enumerated() where comparison.status == .regression {
            guard let secondMeasurement = confirmationByID[comparison.workloadID] else { continue }
            let second = compareSingle(secondMeasurement, baseline: baseline, compatible: compatible)
            if second.status == .regression {
                comparisons[index] = second.replacing(
                    status: .regression,
                    message: "confirmed on rerun: \(second.message ?? "regression repeated")"
                )
            } else if second.status == .checksumMismatch || second.status == .unstable {
                comparisons[index] = second
            } else {
                comparisons[index] = comparison.replacing(
                    status: .watch,
                    message: "initial regression was not confirmed on rerun (\(second.message ?? "second pass did not exceed threshold"))"
                )
            }
        }
    }

    let report = CheckReport(
        recordedAt: Timestamp.now(),
        environment: environment,
        metric: measurements.first?.metric ?? metric,
        baselinePath: baselinePath,
        baselineMatched: compatible,
        requireBaseline: requireBaseline,
        samplesPerProcess: configuration.samples,
        processCount: configuration.processes,
        results: comparisons
    )
    if let outputPath = options.value("--output") {
        try writeJSON(report, to: outputPath)
    }
    writeStdout(ReportRenderer.renderCheck(report, format: format), appendNewline: format == .text)
    return report.summary.exitCode(requireBaseline: requireBaseline)
}

private func commandRecord(_ arguments: [String]) throws -> Int32 {
    let options = try ParsedOptions(
        arguments,
        valueOptions: measurementValueOptions.union(["--baseline"]),
        flagOptions: ["--force", "--allow-debug"]
    )
    let configuration = try parseMeasurementConfiguration(options)
    let descriptors = try selectedWorkloads(filter: options.value("--filter"))
    let baselinePath = options.value("--baseline") ?? PerformanceEnvironment.defaultBaselineRelativePath
    let baselineURL = URL(fileURLWithPath: baselinePath)
    let environment = PerformanceEnvironment.current()
    if environment.buildConfiguration != "release" && !options.has("--allow-debug") {
        throw CLIError.runtime("Recording baselines requires a release build; use `swift build -c release` or pass --allow-debug.")
    }
    let metric = PerformanceClock.detect().metric
    let measurements = try PerformanceRunner.measure(
        workloadIDs: descriptors.map(\.id),
        configuration: configuration
    )
    guard !measurements.isEmpty else {
        throw CLIError.runtime("No workloads were measured.")
    }
    guard measurements.allSatisfy({ $0.metric == metric }) else {
        throw CLIError.runtime("Measurements used different metrics than expected.")
    }

    var existing: PerformanceBaseline?
    if FileManager.default.fileExists(atPath: baselinePath) {
        existing = try PerformanceBaseline.load(from: baselineURL)
    }
    let force = options.has("--force")
    if let existing {
        let compatible = existing.isCompatible(with: environment, metric: metric)
        if !compatible && !force {
            throw CLIError.runtime(
                "Baseline '\(baselinePath)' belongs to a different environment or metric; pass --force to replace it."
            )
        }
        if compatible {
            for measurement in measurements {
                guard let old = existing.workloads[measurement.workloadID] else { continue }
                if old.checksum != measurement.checksum && !force {
                    throw CLIError.runtime(
                        "Refusing to record '\(measurement.workloadID)' because its checksum changed; review the output change and pass --force."
                    )
                }
                if old.median > 0, measurement.median > old.median * 1.25, !force {
                    let ratio = measurement.median / old.median
                    throw CLIError.runtime(
                        String(
                            format: "Refusing to record '%@' because it is %.1f%% slower than the existing baseline; pass --force to accept it.",
                            measurement.workloadID,
                            (ratio - 1.0) * 100.0
                        )
                    )
                }
            }
        }
    }

    let filter = options.value("--filter")
    var workloads: [String: BaselineWorkload] = [:]
    if let filter, !filter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
       let existing,
       existing.isCompatible(with: environment, metric: metric) {
        workloads = existing.workloads
    }
    for measurement in measurements {
        guard let descriptor = WorkloadCatalog.descriptor(for: measurement.workloadID) else { continue }
        workloads[measurement.workloadID] = BaselineWorkload(
            checksum: measurement.checksum,
            samples: measurement.samples,
            median: measurement.median,
            mad: measurement.mad,
            thresholdPct: descriptor.thresholdPct,
            absoluteFloor: descriptor.absoluteFloor
        )
    }
    let recordedAt = Timestamp.now()
    let baseline = PerformanceBaseline(
        environment: environment,
        metric: metric,
        recordedAt: recordedAt,
        workloads: workloads
    )
    try baseline.save(to: baselineURL)

    writeStdout("Recorded \(measurements.count) workload(s) to \(baselinePath)", appendNewline: true)
    writeStdout(
        "environment: \(environment.buildConfiguration), \(environment.architecture), Swift \(environment.swiftVersion), macOS \(environment.osVersion)",
        appendNewline: true
    )
    writeStdout("metric: \(metric.label)", appendNewline: true)
    writeStdout(
        "Run `VelaProfiler check` or `make profile-check` to gate against this baseline.",
        appendNewline: true
    )
    return 0
}

private func commandCompare(_ arguments: [String]) throws -> Int32 {
    let options = try ParsedOptions(
        arguments,
        valueOptions: ["--baseline", "--current"],
        flagOptions: []
    )
    guard let baselinePath = options.value("--baseline") else {
        throw CLIError.usage("compare requires --baseline PATH.")
    }
    guard let currentPath = options.value("--current") else {
        throw CLIError.usage("compare requires --current PATH.")
    }
    let baseline = try PerformanceBaseline.load(from: URL(fileURLWithPath: baselinePath))
    let current = try PerformanceBaseline.load(from: URL(fileURLWithPath: currentPath))
    guard baseline.environment.isCompatible(with: current.environment),
          baseline.metric == current.metric else {
        throw CLIError.runtime("The two baselines do not share a compatible environment and metric.")
    }

    var comparisons: [WorkloadComparison] = []
    for workloadID in baseline.workloads.keys.sorted() {
        guard let old = baseline.workloads[workloadID],
              let new = current.workloads[workloadID] else { continue }
        let measurement = WorkloadMeasurement(
            workloadID: workloadID,
            metric: current.metric,
            checksum: new.checksum,
            samples: new.samples,
            median: new.median,
            mad: new.mad,
            min: PerformanceStatistics.minimum(new.samples),
            iterations: 0
        )
        comparisons.append(
            PerformanceComparison.compare(
                measurement: measurement,
                baseline: old,
                compatible: true,
                thresholdPct: old.thresholdPct,
                absoluteFloor: old.absoluteFloor
            )
        )
    }
    guard !comparisons.isEmpty else {
        throw CLIError.runtime("The two baselines have no workloads in common.")
    }
    writeStdout(
        ReportRenderer.renderComparisons(
            comparisons,
            title: "Vela baseline comparison: \(baselinePath) -> \(currentPath)"
        ),
        appendNewline: true
    )
    return CheckSummary(comparisons: comparisons).exitCode(requireBaseline: false)
}

private func commandRunOne(_ arguments: [String]) throws -> Int32 {
    let options = try ParsedOptions(
        arguments,
        valueOptions: ["--workload", "--samples", "--iterations"],
        flagOptions: []
    )
    guard let workloadID = options.value("--workload") else {
        throw CLIError.usage("_run-one requires --workload ID.")
    }
    let samples = options.value("--samples").flatMap(Int.init) ?? 7
    let iterations: Int?
    if let raw = options.value("--iterations") {
        if raw.lowercased() == "auto" {
            iterations = nil
        } else {
            guard let value = Int(raw), value >= 1 else {
                throw CLIError.usage("--iterations must be 'auto' or a positive integer.")
            }
            iterations = value
        }
    } else {
        iterations = nil
    }
    let result = try PerformanceRunner.measureInChild(
        workloadID: workloadID,
        samples: samples,
        iterations: iterations
    )
    let data = try JSONEncoder().encode(result)
    FileHandle.standardOutput.write(data)
    return 0
}

private func runCLI(_ arguments: [String]) throws -> Int32 {
    guard let command = arguments.first else {
        printUsage()
        return 0
    }
    let rest = Array(arguments.dropFirst())
    if command == "--version" || command == "-v" {
        writeStdout("VelaProfiler \(profilerVersion)", appendNewline: true)
        return 0
    }
    if command == "--help" || command == "-h" || rest.contains("--help") || rest.contains("-h") {
        printUsage()
        return 0
    }
    switch command {
    case "list":
        return try commandList(rest)
    case "run":
        return try commandRun(rest)
    case "check":
        return try commandCheck(rest)
    case "record":
        return try commandRecord(rest)
    case "compare":
        return try commandCompare(rest)
    case "_run-one":
        return try commandRunOne(rest)
    default:
        throw CLIError.usage("Unknown command '\(command)'. Run `VelaProfiler --help`.")
    }
}

do {
    let code = try runCLI(Array(CommandLine.arguments.dropFirst()))
    exit(code)
} catch let error as CLIError {
    writeStderr("error: \(error.message)")
    exit(error.exitCode)
} catch {
    writeStderr("error: \(error.localizedDescription)")
    exit(2)
}
