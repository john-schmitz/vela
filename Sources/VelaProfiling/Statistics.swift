import Foundation

public enum PerformanceStatistics {
    public static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 {
            return sorted[middle]
        }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }

    /// Scaled median absolute deviation: `1.4826 * median(|x - median|)`.
    public static func scaledMAD(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let center = median(values)
        let deviations = values.map { abs($0 - center) }
        return 1.4826 * median(deviations)
    }

    public static func minimum(_ values: [Double]) -> Double {
        values.min() ?? 0
    }

    public static func relativeDispersion(_ values: [Double]) -> Double {
        let center = median(values)
        guard center > 0 else { return 0 }
        return scaledMAD(values) / center
    }

    /// One-sided Mann-Whitney U test for "current is larger than baseline".
    /// Uses a tie-corrected normal approximation, which is appropriate for the
    /// 21+ samples collected per workload by the isolated child processes.
    public static func mannWhitneyGreaterPValue(current: [Double], baseline: [Double]) -> Double {
        let n1 = current.count
        let n2 = baseline.count
        guard n1 > 0, n2 > 0 else { return 1 }
        guard n1 + n2 >= 2 else { return 1 }

        struct Entry {
            let value: Double
            let isCurrent: Bool
        }

        let combined = current.map { Entry(value: $0, isCurrent: true) }
            + baseline.map { Entry(value: $0, isCurrent: false) }
        let sorted = combined.sorted { $0.value < $1.value }

        var rankSumCurrent = 0.0
        var tieCorrection = 0.0
        var index = 0
        while index < sorted.count {
            var end = index + 1
            while end < sorted.count, sorted[end].value == sorted[index].value {
                end += 1
            }
            let averageRank = Double(index + 1 + end) / 2.0
            for position in index..<end where sorted[position].isCurrent {
                rankSumCurrent += averageRank
            }
            let tieSize = Double(end - index)
            if tieSize > 1 {
                tieCorrection += tieSize * tieSize * tieSize - tieSize
            }
            index = end
        }

        let total = Double(n1 + n2)
        let mean = Double(n1 * n2) / 2.0
        let tieAdjusted = (total + 1.0) - tieCorrection / (total * (total - 1.0))
        let variance = Double(n1 * n2) * tieAdjusted / 12.0
        guard variance > 0 else { return 1 }

        let uCurrent = rankSumCurrent - Double(n1 * (n1 + 1)) / 2.0
        // Continuity correction for the upper tail.
        let corrected = max(0, uCurrent - mean - 0.5)
        let z = corrected / sqrt(variance)
        return 0.5 * erfc(z / sqrt(2.0))
    }
}
