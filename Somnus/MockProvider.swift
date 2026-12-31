import Foundation

/// Seeded, deterministic fake data. A given calendar day always produces the same night
/// and metrics, whatever range is asked for.
nonisolated struct MockProvider: HealthDataProviding {
    /// Returns no data, to show the empty / denied state.
    var isEmpty = false
    var now = Date()
    var calendar = Calendar.current

    func requestAuthorization() async throws {}

    func sleepNights(days: Int) async throws -> [SleepNight] {
        guard !isEmpty else { return [] }
        let days = NightBuilder.days(count: days, endingAt: now, calendar: calendar)
        return NightBuilder.nights(from: days.flatMap(segments(endingOn:)), days: days, calendar: calendar)
    }

    func dailyMetrics(days: Int) async throws -> [DailyMetric] {
        guard !isEmpty else { return [] }
        return NightBuilder.days(count: days, endingAt: now, calendar: calendar).map { day in
            var random = SeededGenerator(day: day, salt: 1)
            return DailyMetric(
                day: day,
                restingHeartRate: Double.random(in: 52...60, using: &random).rounded(),
                hrv: Double.random(in: 38...72, using: &random).rounded(),
                heartRate: Double.random(in: 64...78, using: &random).rounded(),
                steps: Double.random(in: 3_500...12_000, using: &random).rounded(),
                activeEnergy: Double.random(in: 250...650, using: &random).rounded(),
                exerciseMinutes: Double.random(in: 10...75, using: &random).rounded(),
                strain: Strain.points(heartRates: heartRates(on: day), maxHeartRate: Strain.maxHeartRate(age: 32))
            )
        }
    }

    /// A day of 5-minute heart-rate averages for a 32-year-old: about 12 waking hours of
    /// everyday movement plus one workout of 20 to 60 minutes.
    private func heartRates(on day: Date) -> [Double] {
        var random = SeededGenerator(day: day, salt: 2)
        let everyday = (0..<144).map { _ in Double.random(in: 62...108, using: &random) }
        let workout = (0..<Int.random(in: 4...12, using: &random)).map { _ in
            Double.random(in: 120...172, using: &random)
        }
        return everyday + workout
    }

    /// One night of roughly 90-minute cycles: deep sleep early, REM growing towards morning.
    private func segments(endingOn day: Date) -> [SleepSegment] {
        var random = SeededGenerator(day: day, salt: 0)
        // Bedtime between 10:30pm and 12:15am, asleep for 6.2 to 8.4 hours.
        var cursor = day.addingTimeInterval(Double.random(in: -90...15, using: &random) * 60)
        let end = cursor.addingTimeInterval(Double.random(in: 6.2...8.4, using: &random) * 3600)
        var segments: [SleepSegment] = []
        var cycle = 0.0
        while cursor < end {
            let plan: [(SleepStage, ClosedRange<Double>)] = [
                (.core, 25...40),
                (.deep, cycle < 3 ? 15...30 : 3...8),
                (.core, 15...25),
                (.rem, (8 + cycle * 5)...(14 + cycle * 5)),
                (.awake, 1...5),
            ]
            for (stage, range) in plan where cursor < end {
                let stop = min(cursor.addingTimeInterval(Double.random(in: range, using: &random) * 60), end)
                segments.append(SleepSegment(stage: stage, start: cursor, end: stop, source: "mock.watch"))
                cursor = stop
            }
            cycle += 1
        }
        return segments
    }
}

/// SplitMix64, seeded from a calendar day so the same day always gives the same numbers.
private nonisolated struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(day: Date, salt: UInt64) {
        state = UInt64(bitPattern: Int64(day.timeIntervalSinceReferenceDate)) &* 0x9E37_79B9_7F4A_7C15 &+ salt
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
