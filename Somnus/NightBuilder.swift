import Foundation

/// Pure helpers that turn raw sleep segments into nights. No HealthKit.
nonisolated enum NightBuilder {
    /// The last `count` calendar days ending today, oldest first, each as start-of-day.
    static func days(count: Int, endingAt now: Date, calendar: Calendar) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return (0..<max(count, 0)).reversed().compactMap {
            calendar.date(byAdding: .day, value: -$0, to: today)
        }
    }

    /// A night belongs to the day it ends on: 6pm the previous day to noon on `day`.
    static func window(for day: Date, calendar: Calendar) -> DateInterval {
        let start = calendar.date(byAdding: .hour, value: -6, to: day) ?? day.addingTimeInterval(-6 * 3600)
        let end = calendar.date(byAdding: .hour, value: 12, to: day) ?? day.addingTimeInterval(12 * 3600)
        return DateInterval(start: start, end: end)
    }

    /// One night per day that has any sleep. Segments are clipped to the night's window.
    static func nights(from segments: [SleepSegment], days: [Date], calendar: Calendar) -> [SleepNight] {
        days.compactMap { day in
            let window = window(for: day, calendar: calendar)
            let clipped = segments.compactMap { segment -> SleepSegment? in
                var clippedSegment = segment
                clippedSegment.start = max(segment.start, window.start)
                clippedSegment.end = min(segment.end, window.end)
                return clippedSegment.start < clippedSegment.end ? clippedSegment : nil
            }
            let night = SleepNight(day: day, segments: dedupe(clipped))
            return night.asleepMinutes > 0 ? night : nil
        }
    }

    /// Removes overlap so no minute is counted twice. Where sources overlap (iPhone and Watch),
    /// the source with stage data wins; other sources only fill time it did not cover.
    static func dedupe(_ segments: [SleepSegment]) -> [SleepSegment] {
        let sources = Dictionary(grouping: segments, by: \.source).map { source, group in
            (hasStages: group.contains { [.core, .deep, .rem].contains($0.stage) } ? 1 : 0,
             minutes: group.reduce(0) { $0 + $1.minutes },
             source: source,
             segments: group.sorted { $0.start < $1.start })
        }
        // Source name is the last tie-break so the result is deterministic.
        let ranked = sources.sorted {
            ($0.hasStages, $0.minutes, $0.source) > ($1.hasStages, $1.minutes, $1.source)
        }
        var kept: [SleepSegment] = []
        for source in ranked {
            for segment in source.segments {
                kept.append(contentsOf: uncovered(segment, by: kept))
            }
        }
        return kept.sorted { $0.start < $1.start }
    }

    /// The parts of `segment` that no segment in `kept` already covers.
    private static func uncovered(_ segment: SleepSegment, by kept: [SleepSegment]) -> [SleepSegment] {
        var pieces = [segment]
        for cover in kept where cover.end > segment.start && cover.start < segment.end {
            pieces = pieces.flatMap { piece -> [SleepSegment] in
                guard cover.end > piece.start, cover.start < piece.end else { return [piece] }
                var remaining: [SleepSegment] = []
                if cover.start > piece.start {
                    var left = piece
                    left.end = cover.start
                    remaining.append(left)
                }
                if cover.end < piece.end {
                    var right = piece
                    right.start = cover.end
                    remaining.append(right)
                }
                return remaining
            }
        }
        return pieces
    }
}
