import Foundation

/// Daily strain: how hard the heart worked across the day. Pure: no HealthKit.
///
/// This is Edwards' summated heart-rate-zone method (Edwards, 1993), a published way to
/// measure training load. Each minute scores points by how close heart rate is to maximum:
///
/// | Share of maximum heart rate | Points per minute |
/// |---|---|
/// | below 50% | 0 |
/// | 50–60% | 1 |
/// | 60–70% | 2 |
/// | 70–80% | 3 |
/// | 80–90% | 4 |
/// | 90% and above | 5 |
///
/// The day's strain is the sum. It has no upper limit: an easy day is a few dozen points,
/// an hour of hard running alone is around 240. Read it against your own average.
///
/// Maximum heart rate is estimated from age with Tanaka, Monahan & Seals (2001):
/// 208 − 0.7 × age. That estimate is off by 10 beats or more for many people, so strain is a
/// guide, not a measurement.
nonisolated enum Strain {
    // shortcut: heart rate is averaged over 5-minute buckets before scoring, which smooths
    // short spikes; score per-sample if interval sessions need to count exactly.
    static let bucketMinutes = 5

    static func maxHeartRate(age: Int) -> Double {
        208 - 0.7 * Double(age)
    }

    static func zone(heartRate: Double, maxHeartRate: Double) -> Int {
        guard maxHeartRate > 0 else { return 0 }
        let share = heartRate / maxHeartRate
        return [0.5, 0.6, 0.7, 0.8, 0.9].count { share >= $0 }
    }

    /// - Parameter heartRates: one average heart rate per bucket that has data.
    static func points(heartRates: [Double], maxHeartRate: Double) -> Double {
        heartRates.reduce(0) {
            $0 + Double(zone(heartRate: $1, maxHeartRate: maxHeartRate) * bucketMinutes)
        }
    }
}
