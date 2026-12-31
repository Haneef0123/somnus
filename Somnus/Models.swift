import Foundation

nonisolated enum SleepStage: String, CaseIterable, Sendable {
    case core, deep, rem, awake
    /// Sources without stage tracking (an iPhone on its own) report one undifferentiated "asleep".
    case unspecified

    var isAsleep: Bool { self != .awake }
}

nonisolated struct SleepSegment: Equatable, Sendable {
    var stage: SleepStage
    var start: Date
    var end: Date
    /// Bundle identifier of the app or device that wrote the sample.
    var source: String

    var minutes: Double { end.timeIntervalSince(start) / 60 }
}

nonisolated struct SleepNight: Equatable, Sendable, Identifiable {
    /// Start of the calendar day the night ends on (the wake-up day).
    var day: Date
    /// De-duplicated, non-overlapping, sorted by start. See `NightBuilder`.
    var segments: [SleepSegment]

    var id: Date { day }

    func minutes(in stage: SleepStage) -> Double {
        segments.reduce(0) { $1.stage == stage ? $0 + $1.minutes : $0 }
    }

    var asleepMinutes: Double {
        segments.reduce(0) { $1.stage.isAsleep ? $0 + $1.minutes : $0 }
    }

    /// Whole minutes in a stage, for display.
    func displayMinutes(in stage: SleepStage) -> Double {
        minutes(in: stage).rounded()
    }

    /// Total sleep for display: the sum of the rounded stage values, so the stage rows
    /// always add up to the total shown next to them.
    var displayAsleepMinutes: Double {
        SleepStage.allCases.reduce(0) { $1.isAsleep ? $0 + displayMinutes(in: $1) : $0 }
    }

    var bedtime: Date? { segments.first { $0.stage.isAsleep }?.start }
    var wakeTime: Date? { segments.last { $0.stage.isAsleep }?.end }
}

nonisolated struct DailyMetric: Equatable, Sendable, Identifiable {
    var day: Date
    /// Beats per minute.
    var restingHeartRate: Double?
    /// SDNN, milliseconds.
    var hrv: Double?
    /// Daily average, beats per minute.
    var heartRate: Double?
    var steps: Double?
    /// Kilocalories.
    var activeEnergy: Double?
    var exerciseMinutes: Double?
    /// Heart-rate load in points; see `Strain`. Nil without heart rate data or a known age.
    var strain: Double?

    var id: Date { day }

    var hasActivity: Bool { steps != nil || activeEnergy != nil || exerciseMinutes != nil }
    var hasData: Bool { hasActivity || restingHeartRate != nil || hrv != nil || heartRate != nil }
}
