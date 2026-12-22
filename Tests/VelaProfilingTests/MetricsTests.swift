import Foundation
import Testing
import VelaProfiling

@Suite("Measurement clock")
struct MetricsTests {
    @Test("Clock advances across measurable work")
    func clockAdvances() {
        let clock = PerformanceClock.detect()
        let before = clock.read()
        var value: UInt64 = 0
        for index in 0..<200_000 {
            value = value &* 2_862_933_555_777_941_757 &+ UInt64(index)
        }
        _ = perfBlackHole(value)
        let after = clock.read()
        #expect(after > before)
        #expect(clock.metric == .instructionsPerOperation || clock.metric == .cpuNanosecondsPerOperation)
    }
}
