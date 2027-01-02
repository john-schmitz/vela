import Foundation
import Testing
import VelaProfiling

@Suite("Performance statistics")
struct PerformanceStatisticsTests {
    @Test("Median handles odd and even counts")
    func median() {
        #expect(PerformanceStatistics.median([3, 1, 2]) == 2)
        #expect(PerformanceStatistics.median([1, 2, 3, 4]) == 2.5)
        #expect(PerformanceStatistics.median([]) == 0)
    }

    @Test("Scaled MAD matches 1.4826 times the median deviation")
    func scaledMAD() {
        let mad = PerformanceStatistics.scaledMAD([10, 11, 12, 13, 14])
        #expect(abs(mad - 1.4826) < 1e-9)
    }

    @Test("Mann-Whitney detects a clear one-sided shift")
    func mannWhitneyShift() {
        let baseline = (100...120).map(Double.init)
        let current = (130...150).map(Double.init)
        let p = PerformanceStatistics.mannWhitneyGreaterPValue(
            current: current,
            baseline: baseline
        )
        #expect(p < 0.0001)
    }

    @Test("Mann-Whitney does not flag small overlapping distributions")
    func mannWhitneyOverlap() {
        let baseline = (100...120).map(Double.init)
        let current = (101...121).map(Double.init)
        let p = PerformanceStatistics.mannWhitneyGreaterPValue(
            current: current,
            baseline: baseline
        )
        #expect(p > 0.01)
    }

    @Test("Mann-Whitney handles identical samples and ties")
    func mannWhitneyIdentical() {
        let values = Array(repeating: 100.0, count: 21)
        let p = PerformanceStatistics.mannWhitneyGreaterPValue(
            current: values,
            baseline: values
        )
        #expect(p == 1.0)
    }

    @Test("Checksum is stable and sensitive to input changes")
    func checksumStability() {
        var first = PerfChecksum()
        first.combine("left")
        first.combine(42)

        var second = PerfChecksum()
        second.combine("left")
        second.combine(42)

        var different = PerfChecksum()
        different.combine("right")
        different.combine(42)

        #expect(first.value == second.value)
        #expect(first.value != different.value)
    }
}
