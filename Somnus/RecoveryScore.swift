import Foundation

/// The Somnus recovery score, 0–100: how today compares with your own recent normal.
/// Pure: no HealthKit, no clock.
///
/// Original to this app. It follows the approach used in heart-rate-variability research:
/// judge each reading against the person's own rolling baseline, not against other people,
/// and compare HRV on a log scale because its spread grows with its size.
///
/// Three parts, each placed on a 0–1 scale and then weighted:
///
/// - **HRV, 50%.** Today's ln(HRV) against the baseline's mean and standard deviation.
/// - **Resting heart rate, 25%.** The same, where lower is better.
/// - **Sleep, 25%.** Last night's sleep score ÷ 100.
///
/// For HRV and resting heart rate, the scale is 0 at two standard deviations worse than
/// your mean, ⅔ at your mean, and 1 at one standard deviation better or more. So a normal
/// day with a perfect night scores 75.
///
/// A part is neutral (⅔) when it cannot be judged: today's value is missing, there are
/// fewer than 7 baseline days (the same week Apple's Vitals app asks for before it shows a
/// typical range), or there was no night. With neither HRV nor resting heart rate today
/// there is no score.
///
/// Not medical advice: illness, alcohol, altitude and medication all move these numbers.
nonisolated enum RecoveryScore {
    static let neutral = 2.0 / 3

    /// - Parameter baseline: earlier days, in any order. `today` must not be among them.
    static func compute(today: DailyMetric, baseline: [DailyMetric], sleepScore: Int?) -> Int? {
        guard today.hrv != nil || today.restingHeartRate != nil else { return nil }
        let hrv = position(
            of: today.hrv.map { log($0) },
            in: baseline.compactMap(\.hrv).map { log($0) },
            minimumSpread: 0.05,
            higherIsBetter: true
        )
        let resting = position(
            of: today.restingHeartRate,
            in: baseline.compactMap(\.restingHeartRate),
            minimumSpread: 1,
            higherIsBetter: false
        )
        let sleep = sleepScore.map { Double($0) / 100 } ?? neutral
        return Int((100 * (0.5 * hrv + 0.25 * resting + 0.25 * sleep)).rounded())
    }

    /// Where `value` sits against its baseline, 0...1.
    /// - Parameter minimumSpread: floor for the standard deviation, so a very steady
    ///   baseline does not turn a tiny change into a large swing.
    static func position(
        of value: Double?,
        in baseline: [Double],
        minimumSpread: Double,
        higherIsBetter: Bool
    ) -> Double {
        guard let value, baseline.count >= 7 else { return neutral }
        let mean = baseline.reduce(0, +) / Double(baseline.count)
        let variance = baseline.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(baseline.count)
        let deviations = (value - mean) / max(variance.squareRoot(), minimumSpread)
        return min(max(((higherIsBetter ? deviations : -deviations) + 2) / 3, 0), 1)
    }
}
