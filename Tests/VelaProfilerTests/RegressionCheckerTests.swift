import Foundation
import Testing
@testable import VelaProfiler

@Suite("Performance regression detection")
struct RegressionCheckerTests {
    @Test func slowerThanToleranceFailsAndFasterPasses() throws {
        let baseline = report(median: 1_000_000)
        let regressed = report(median: 1_250_000)
        let improved = report(median: 800_000)

        let regression = try RegressionChecker.compare(
            baseline: baseline,
            current: regressed,
            tolerance: 0.20
        )
        #expect(regression.count == 1)
        #expect(regression[0].isRegression)
        #expect(abs(regression[0].change - 0.25) < 0.000_001)

        let improvement = try RegressionChecker.compare(
            baseline: baseline,
            current: improved,
            tolerance: 0.20
        )
        #expect(!improvement[0].isRegression)
        #expect(abs(improvement[0].change + 0.20) < 0.000_001)
    }

    @Test func sampleCountMayDifferButWorkloadIdentityMayNot() throws {
        let baseline = report(median: 1_000_000, samples: 15)
        let current = report(median: 1_100_000, samples: 31)
        #expect(try RegressionChecker.compare(baseline: baseline, current: current, tolerance: 0.20).count == 1)

        let changedChecksum = report(median: 1_000_000, checksum: 99)
        #expect(throws: ProfilerError.incompatibleBenchmark("search")) {
            try RegressionChecker.compare(baseline: baseline, current: changedChecksum, tolerance: 0.20)
        }

        let changedIterations = report(median: 1_000_000, iterations: 200)
        #expect(throws: ProfilerError.incompatibleBenchmark("search")) {
            try RegressionChecker.compare(baseline: baseline, current: changedIterations, tolerance: 0.20)
        }
    }

    @Test func changedBenchmarkSetRequiresAnIntentionalRebaseline() {
        let baseline = report(median: 1_000_000)
        let current = ProfileReport(
            capturedAt: Date(timeIntervalSince1970: 0),
            benchmarks: [result(name: "geometry", median: 1_000_000)]
        )
        #expect(throws: ProfilerError.benchmarkSetChanged) {
            try RegressionChecker.compare(baseline: baseline, current: current, tolerance: 0.20)
        }
    }

    @Test func statisticsUseMedianAndNearestRankP90() {
        #expect(Statistics.median([9, 1, 5]) == 5)
        #expect(Statistics.median([1, 3, 8, 10]) == 5.5)
        #expect(Statistics.p90([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) == 9)
    }

    @Test func reportRoundTripsThroughJSON() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = directory.appendingPathComponent("nested/profile.json")
        defer { try? FileManager.default.removeItem(at: directory) }

        let original = report(median: 1_234_567, samples: 17)
        try ReportIO.write(original, to: url)
        #expect(try ReportIO.read(from: url) == original)
    }

    private func report(
        median: Double,
        samples: Int = 15,
        iterations: Int = 100,
        checksum: UInt64 = 42
    ) -> ProfileReport {
        ProfileReport(
            capturedAt: Date(timeIntervalSince1970: 0),
            benchmarks: [result(
                name: "search",
                median: median,
                samples: samples,
                iterations: iterations,
                checksum: checksum
            )]
        )
    }

    private func result(
        name: String,
        median: Double,
        samples: Int = 15,
        iterations: Int = 100,
        checksum: UInt64 = 42
    ) -> BenchmarkResult {
        BenchmarkResult(
            name: name,
            iterations: iterations,
            samples: samples,
            medianNanoseconds: median,
            minimumNanoseconds: median,
            p90Nanoseconds: median,
            checksum: checksum
        )
    }
}
