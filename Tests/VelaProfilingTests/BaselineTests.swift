import Foundation
import Testing
import VelaProfiling

@Suite("Baseline and comparison logic")
struct BaselineTests {
    private func environment(swift: String = "6.1") -> PerformanceEnvironment {
        PerformanceEnvironment(
            platform: "macos",
            architecture: "arm64",
            swiftVersion: swift,
            buildConfiguration: "release",
            osVersion: "15.6.1",
            osBuild: "24G90",
            chip: "Apple M3",
            translated: false
        )
    }

    private func stableSamples(center: Double) -> [Double] {
        (0..<21).map { center + Double($0 % 3) * 0.1 }
    }

    private func measurement(
        median: Double,
        samples: [Double],
        mad: Double = 0.15,
        checksum: String = "fnv1a:same"
    ) -> WorkloadMeasurement {
        WorkloadMeasurement(
            workloadID: "sample.workload",
            metric: .instructionsPerOperation,
            checksum: checksum,
            samples: samples,
            median: median,
            mad: mad,
            min: samples.min() ?? median,
            iterations: 100
        )
    }

    private func baselineEntry(
        median: Double,
        samples: [Double],
        mad: Double = 0.15,
        checksum: String = "fnv1a:same"
    ) -> BaselineWorkload {
        BaselineWorkload(
            checksum: checksum,
            samples: samples,
            median: median,
            mad: mad,
            thresholdPct: 8,
            absoluteFloor: 1
        )
    }

    @Test("Baseline round-trips through JSON")
    func jsonRoundTrip() throws {
        let original = PerformanceBaseline(
            environment: environment(),
            metric: .instructionsPerOperation,
            recordedAt: "2026-01-01T00:00:00Z",
            workloads: [
                "sample.workload": baselineEntry(
                    median: 1000,
                    samples: stableSamples(center: 1000)
                ),
            ]
        )
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(PerformanceBaseline.self, from: data)
        #expect(decoded == original)
        #expect(decoded.isCompatible(with: environment(), metric: .instructionsPerOperation))
    }

    @Test("Compatibility requires platform, arch, Swift minor, build config, translation, and metric")
    func compatibility() {
        let base = environment()
        #expect(base.isCompatible(with: base))
        #expect(base.isCompatible(with: environment(swift: "6.1")) == true)
        #expect(base.isCompatible(with: environment(swift: "6.0")) == false)

        let baseline = PerformanceBaseline(
            environment: base,
            metric: .instructionsPerOperation,
            recordedAt: "now",
            workloads: [:]
        )
        #expect(baseline.isCompatible(with: base, metric: .instructionsPerOperation))
        #expect(!baseline.isCompatible(with: base, metric: .cpuNanosecondsPerOperation))
    }

    @Test("A significant increase above threshold is a regression")
    func regression() {
        let samples = stableSamples(center: 130)
        let current = measurement(
            median: 130,
            samples: samples,
            mad: 0.15
        )
        let baseline = baselineEntry(
            median: 100,
            samples: stableSamples(center: 100),
            mad: 0.15
        )
        let comparison = PerformanceComparison.compare(
            measurement: current,
            baseline: baseline
        )
        #expect(comparison.status == .regression)
        #expect(comparison.thresholdPct == 8)
    }

    @Test("Half-threshold movement is a watch, not a regression")
    func watch() {
        let current = measurement(median: 105, samples: stableSamples(center: 105))
        let baseline = baselineEntry(median: 100, samples: stableSamples(center: 100))
        let comparison = PerformanceComparison.compare(measurement: current, baseline: baseline)
        #expect(comparison.status == .watch)
    }

    @Test("A large improvement is informational")
    func improved() {
        let current = measurement(median: 85, samples: stableSamples(center: 85))
        let baseline = baselineEntry(median: 100, samples: stableSamples(center: 100))
        let comparison = PerformanceComparison.compare(measurement: current, baseline: baseline)
        #expect(comparison.status == .improved)
    }

    @Test("Checksum changes fail separately and are never reported as speedups")
    func checksumMismatch() {
        let current = measurement(
            median: 80,
            samples: stableSamples(center: 80),
            checksum: "fnv1a:changed"
        )
        let baseline = baselineEntry(median: 100, samples: stableSamples(center: 100))
        let comparison = PerformanceComparison.compare(measurement: current, baseline: baseline)
        #expect(comparison.status == .checksumMismatch)
    }

    @Test("Noisy samples are marked unstable")
    func unstable() {
        let noisy = (0..<21).map { $0 % 2 == 0 ? 50.0 : 150.0 }
        let current = measurement(median: 100, samples: noisy, mad: 74.13)
        let baseline = baselineEntry(median: 100, samples: stableSamples(center: 100))
        let comparison = PerformanceComparison.compare(measurement: current, baseline: baseline)
        #expect(comparison.status == .unstable)
    }

    @Test("Missing or incompatible baseline yields NEW")
    func newWorkload() {
        let current = measurement(median: 100, samples: stableSamples(center: 100))
        let missing = PerformanceComparison.compare(measurement: current, baseline: nil)
        #expect(missing.status == .new)

        let incompatible = PerformanceComparison.compare(
            measurement: current,
            baseline: baselineEntry(median: 100, samples: stableSamples(center: 100)),
            compatible: false
        )
        #expect(incompatible.status == .new)
    }

    @Test("Exit codes distinguish failure, instability, and required baselines")
    func exitCodes() {
        let regression = WorkloadComparison(
            workloadID: "w", status: .regression, currentMedian: 130,
            baselineMedian: 100, delta: 30, ratio: 1.3, pValue: 0.001,
            thresholdPct: 8, absoluteFloor: 1, message: nil
        )
        #expect(CheckSummary(comparisons: [regression]).exitCode(requireBaseline: false) == 1)

        let unstable = WorkloadComparison(
            workloadID: "w", status: .unstable, currentMedian: 100,
            baselineMedian: 100, delta: 0, ratio: 1, pValue: 0.5,
            thresholdPct: 8, absoluteFloor: 1, message: nil
        )
        #expect(CheckSummary(comparisons: [unstable]).exitCode(requireBaseline: false) == 2)

        let fresh = WorkloadComparison(
            workloadID: "w", status: .new, currentMedian: 100,
            baselineMedian: nil, delta: nil, ratio: nil, pValue: nil,
            thresholdPct: 8, absoluteFloor: 1, message: nil
        )
        #expect(CheckSummary(comparisons: [fresh]).exitCode(requireBaseline: false) == 0)
        #expect(CheckSummary(comparisons: [fresh]).exitCode(requireBaseline: true) == 2)
        #expect(CheckSummary(comparisons: []).exitCode(requireBaseline: false) == 0)
    }
}
