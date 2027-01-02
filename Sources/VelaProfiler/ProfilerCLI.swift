import Foundation

enum ProfilerCLI {
    static let usage = """
    Usage:
      VelaProfiler record --output PATH [--samples 15] [--iterations 100]
      VelaProfiler compare BASELINE CURRENT [--tolerance 0.20]

    record   Measure deterministic VelaCore workloads and write a JSON report.
    compare  Fail when a current median is slower than baseline by more than tolerance.
             Tolerance is a ratio: 0.20 allows a 20% regression.

    Run profiler commands in release mode on the same machine and workload.
    """

    static func run(_ arguments: [String]) throws {
        let arguments = Array(arguments.dropFirst())
        guard let command = arguments.first else {
            throw ProfilerError.invalidArguments(usage)
        }
        switch command {
        case "record":
            try record(Array(arguments.dropFirst()))
        case "compare":
            try compare(Array(arguments.dropFirst()))
        case "help", "--help", "-h":
            print(usage)
        default:
            throw ProfilerError.invalidArguments("Unknown command '\(command)'.\n\n\(usage)")
        }
    }

    private static func record(_ arguments: [String]) throws {
        var output: String?
        var samples = 15
        var iterations = 100
        var index = 0
        while index < arguments.count {
            switch arguments[index] {
            case "--output":
                output = try value(after: &index, in: arguments)
            case "--samples":
                samples = try positiveInteger(try value(after: &index, in: arguments), option: "--samples")
            case "--iterations":
                iterations = try positiveInteger(try value(after: &index, in: arguments), option: "--iterations")
            case "--help", "-h":
                print(usage)
                return
            default:
                throw ProfilerError.invalidArguments("Unknown record option '\(arguments[index])'.\n\n\(usage)")
            }
            index += 1
        }
        guard let output else {
            throw ProfilerError.invalidArguments("record requires --output PATH.\n\n\(usage)")
        }

        let report = ProfilerRunner(samples: samples, iterations: iterations).run()
        let url = fileURL(output)
        try ReportIO.write(report, to: url)
        print("Vela release profile (\(samples) samples × \(iterations) iterations)")
        for benchmark in report.benchmarks {
            printRow(
                benchmark.name,
                median: benchmark.medianNanoseconds,
                detail: "min \(milliseconds(benchmark.minimumNanoseconds)) ms, p90 \(milliseconds(benchmark.p90Nanoseconds)) ms"
            )
        }
        print("Wrote \(url.path)")
    }

    private static func compare(_ arguments: [String]) throws {
        var paths: [String] = []
        var tolerance = 0.20
        var index = 0
        while index < arguments.count {
            switch arguments[index] {
            case "--tolerance":
                let raw = try value(after: &index, in: arguments)
                guard let parsed = Double(raw), parsed.isFinite, parsed >= 0 else {
                    throw ProfilerError.invalidArguments("--tolerance must be a finite, non-negative ratio.")
                }
                tolerance = parsed
            case "--help", "-h":
                print(usage)
                return
            default:
                guard !arguments[index].hasPrefix("-") else {
                    throw ProfilerError.invalidArguments("Unknown compare option '\(arguments[index])'.\n\n\(usage)")
                }
                paths.append(arguments[index])
            }
            index += 1
        }
        guard paths.count == 2 else {
            throw ProfilerError.invalidArguments("compare requires BASELINE and CURRENT paths.\n\n\(usage)")
        }

        let baselineURL = fileURL(paths[0])
        let currentURL = fileURL(paths[1])
        do {
            let baseline = try ReportIO.read(from: baselineURL)
            let current = try ReportIO.read(from: currentURL)
            let comparisons = try RegressionChecker.compare(
                baseline: baseline,
                current: current,
                tolerance: tolerance
            )
            print("Vela profile comparison (allowed regression: \(format(tolerance * 100))%)")
            for comparison in comparisons {
                let sign = comparison.change >= 0 ? "+" : ""
                printRow(
                    comparison.name,
                    median: comparison.currentNanoseconds,
                    detail: "baseline \(milliseconds(comparison.baselineNanoseconds)) ms, \(sign)\(format(comparison.change * 100))%"
                        + (comparison.isRegression ? " REGRESSION" : "")
                )
            }
            let regressions = comparisons.filter(\.isRegression)
            guard regressions.isEmpty else {
                throw ProfilerError.invalidReport(
                    "Performance regression detected in \(regressions.count) benchmark(s): "
                        + regressions.map(\.name).joined(separator: ", ")
                )
            }
            print("No performance regressions detected.")
        } catch let error as ProfilerError {
            throw error
        } catch {
            throw ProfilerError.invalidReport(
                "Couldn't compare profiler reports. Record a baseline with 'make profile-baseline' on this machine first.\n\(error.localizedDescription)"
            )
        }
    }

    private static func value(after index: inout Int, in arguments: [String]) throws -> String {
        index += 1
        guard index < arguments.count else {
            throw ProfilerError.invalidArguments("Missing value after \(arguments[index - 1]).")
        }
        return arguments[index]
    }

    private static func positiveInteger(_ raw: String, option: String) throws -> Int {
        guard let value = Int(raw), value > 0 else {
            throw ProfilerError.invalidArguments("\(option) must be a positive integer.")
        }
        return value
    }

    private static func fileURL(_ path: String) -> URL {
        URL(fileURLWithPath: path, relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
            .standardizedFileURL
    }

    private static func printRow(_ name: String, median: Double, detail: String) {
        print("\(name.padding(toLength: 20, withPad: " ", startingAt: 0)) \(milliseconds(median)) ms  \(detail)")
    }

    private static func milliseconds(_ nanoseconds: Double) -> String {
        format(nanoseconds / 1_000_000)
    }

    private static func format(_ value: Double) -> String {
        if value.isInfinite { return "∞" }
        return String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}
