import Foundation

/// The Somnus sleep score, 0–100. Pure: no HealthKit, no clock, no I/O.
///
/// Three parts, added and rounded:
///
/// - **Duration, 50 pts.** Linear in time asleep, full marks at 8 hours, capped there.
/// - **Restorative share, 30 pts.** (deep + REM) ÷ time asleep, linear, full marks at 35% or more.
///   A night without stage data has no deep or REM, so it scores 0 here.
/// - **Consistency, 20 pts.** Standard deviation of bedtime over the last 7 nights
///   (this night and the 6 before it): 20 pts at 30 min or less, 0 pts at 120 min or more,
///   linear in between. With fewer than 7 nights the part is a neutral 10.
nonisolated enum SleepScore {
    /// - Parameter history: other nights, in any order. Only nights before `night` are used.
    static func compute(night: SleepNight, history: [SleepNight]) -> Int {
        let total = durationPoints(night)
            + restorativePoints(night)
            + consistencyPoints(night: night, history: history)
        return Int(total.rounded())
    }

    static func durationPoints(_ night: SleepNight) -> Double {
        50 * min(night.asleepMinutes / 480, 1)
    }

    static func restorativePoints(_ night: SleepNight) -> Double {
        guard night.asleepMinutes > 0 else { return 0 }
        let share = (night.minutes(in: .deep) + night.minutes(in: .rem)) / night.asleepMinutes
        return 30 * min(share / 0.35, 1)
    }

    static func consistencyPoints(night: SleepNight, history: [SleepNight]) -> Double {
        let previous = history.filter { $0.day < night.day }.sorted { $0.day < $1.day }.suffix(6)
        // Minutes from the night's own midnight (negative = before midnight), so 11pm and 1am
        // are 120 min apart instead of wrapping around the clock.
        let bedtimes = (previous + [night]).compactMap { night in
            night.bedtime.map { $0.timeIntervalSince(night.day) / 60 }
        }
        guard bedtimes.count >= 7 else { return 10 }
        let mean = bedtimes.reduce(0, +) / Double(bedtimes.count)
        let variance = bedtimes.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(bedtimes.count)
        return 20 * min(max((120 - variance.squareRoot()) / 90, 0), 1)
    }
}
