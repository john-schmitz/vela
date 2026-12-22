import Darwin
import Foundation

/// The normalized measurement unit used for gating. Retired instructions are preferred
/// because they do not drift with CPU frequency or thermal throttling.
public enum PerformanceMetric: String, Codable, Equatable, Sendable {
    case instructionsPerOperation = "instructions_per_operation"
    case cpuNanosecondsPerOperation = "cpu_nanoseconds_per_operation"

    public var label: String {
        switch self {
        case .instructionsPerOperation:
            return "instructions/operation"
        case .cpuNanosecondsPerOperation:
            return "ns CPU/operation"
        }
    }

    public var shortLabel: String {
        switch self {
        case .instructionsPerOperation:
            return "instructions/op"
        case .cpuNanosecondsPerOperation:
            return "ns CPU/op"
        }
    }
}

/// Reads a monotonically increasing counter suitable for ratio comparisons on one machine.
public struct PerformanceClock: Sendable {
    public let metric: PerformanceMetric

    public init(metric: PerformanceMetric) {
        self.metric = metric
    }

    /// Uses retired process instructions when `proc_pid_rusage` provides them, otherwise
    /// falls back to current-thread CPU time.
    public static func detect() -> PerformanceClock {
        if let instructions = processInstructions(), instructions > 0 {
            return PerformanceClock(metric: .instructionsPerOperation)
        }
        return PerformanceClock(metric: .cpuNanosecondsPerOperation)
    }

    public func read() -> UInt64 {
        switch metric {
        case .instructionsPerOperation:
            if let instructions = Self.processInstructions() {
                return instructions
            }
            return clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        case .cpuNanosecondsPerOperation:
            return clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        }
    }

    public static func processInstructions() -> UInt64? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) { pointer -> Int32 in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { reboundPointer in
                proc_pid_rusage(getpid(), RUSAGE_INFO_V4, reboundPointer)
            }
        }
        guard result == 0 else { return nil }
        return info.ri_instructions
    }

    public static func processCycles() -> UInt64? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) { pointer -> Int32 in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { reboundPointer in
                proc_pid_rusage(getpid(), RUSAGE_INFO_V4, reboundPointer)
            }
        }
        guard result == 0 else { return nil }
        return info.ri_cycles
    }
}

/// Prevents the optimizer from discarding a computed checksum.
@inline(never)
public func perfBlackHole(_ value: UInt64) -> UInt64 {
    value
}
