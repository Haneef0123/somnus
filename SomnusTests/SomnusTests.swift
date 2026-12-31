import Foundation
import Testing
@testable import Somnus

private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
}()

/// Midnight UTC, `offset` days after 1 Jan 2001.
private func day(_ offset: Int) -> Date {
    Date(timeIntervalSinceReferenceDate: Double(offset) * 86_400)
}

/// A night ending on `day(offset)`. `bedtime` is minutes from that midnight (-60 = 11pm).
private func night(_ offset: Int, bedtime: Double = -60, core: Double, deep: Double = 0, rem: Double = 0) -> SleepNight {
    var cursor = day(offset).addingTimeInterval(bedtime * 60)
    let segments = [(SleepStage.core, core), (.deep, deep), (.rem, rem)].compactMap { stage, minutes -> SleepSegment? in
        guard minutes > 0 else { return nil }
        defer { cursor.addTimeInterval(minutes * 60) }
        return SleepSegment(stage: stage, start: cursor, end: cursor.addingTimeInterval(minutes * 60), source: "watch")
    }
    return SleepNight(day: day(offset), segments: segments)
}

/// Six earlier nights with the given bedtimes, so the consistency part has a full week.
private func week(bedtimes: [Double] = Array(repeating: -60, count: 6)) -> [SleepNight] {
    bedtimes.enumerated().map { night($0.offset, bedtime: $0.element, core: 312, deep: 84, rem: 84) }
}

@Suite struct SleepScoreTests {
    @Test func perfectNightScores100() {
        let last = night(6, core: 312, deep: 84, rem: 84) // 8h, 35% restorative
        #expect(SleepScore.compute(night: last, history: week()) == 100)
    }

    @Test func shortNightLosesDurationPoints() {
        let last = night(6, core: 156, deep: 42, rem: 42) // 4h, 35% restorative
        #expect(SleepScore.compute(night: last, history: week()) == 25 + 30 + 20)
    }

    @Test func noDeepOrREMLosesRestorativePoints() {
        let last = night(6, core: 480)
        #expect(SleepScore.compute(night: last, history: week()) == 50 + 0 + 20)
    }

    @Test func fewerThanSevenNightsGetsNeutralConsistency() {
        let last = night(6, core: 312, deep: 84, rem: 84)
        #expect(SleepScore.compute(night: last, history: Array(week().prefix(3))) == 50 + 30 + 10)
        #expect(SleepScore.compute(night: last, history: []) == 90)
    }

    @Test func inconsistentBedtimesLoseConsistencyPoints() {
        // Bedtimes swing ±150 min around the last night's: std dev ≈ 139 min, past the 120 min floor.
        let history = week(bedtimes: [-210, 90, -210, 90, -210, 90])
        let last = night(6, core: 312, deep: 84, rem: 84)
        #expect(SleepScore.compute(night: last, history: history) == 50 + 30 + 0)
    }

    @Test func consistencyIsLinearBetween30And120Minutes() {
        // Six nights at ±81 min around the last night's bedtime: std dev ≈ 75 min,
        // halfway between 30 and 120, so half of the 20 points.
        let history = week(bedtimes: [-141, 21, -141, 21, -141, 21])
        let points = SleepScore.consistencyPoints(night: night(6, core: 480), history: history)
        #expect(abs(points - 10) < 0.1)
    }
}

@Suite struct StrainTests {
    @Test func maxHeartRateFollowsTanaka() {
        #expect(Strain.maxHeartRate(age: 40) == 180)
    }

    @Test func zonesStepEveryTenPercentFromHalfOfMaximum() {
        let zones = [99.0, 100, 119, 120, 140, 160, 180, 210].map {
            Strain.zone(heartRate: $0, maxHeartRate: 200)
        }
        #expect(zones == [0, 1, 1, 2, 3, 4, 5, 5])
    }

    @Test func pointsAreMinutesTimesZone() {
        // An hour in zone 4, ten minutes in zone 1, and rest, which scores nothing.
        let rates = Array(repeating: 165.0, count: 12) + [105, 105] + Array(repeating: 60.0, count: 100)
        #expect(Strain.points(heartRates: rates, maxHeartRate: 200) == 60 * 4 + 10 * 1)
    }

    @Test func noHeartRateMeansNoStrain() {
        #expect(Strain.points(heartRates: [], maxHeartRate: 200) == 0)
    }
}

@Suite struct RecoveryScoreTests {
    /// Eight earlier days: resting heart rate mean 56, SD 2; ln(HRV) mean 4, SD 0.1.
    private let baseline = (0..<8).map {
        DailyMetric(day: day($0), restingHeartRate: $0 % 2 == 0 ? 54 : 58, hrv: exp($0 % 2 == 0 ? 3.9 : 4.1))
    }

    private func reading(logHRV: Double?, resting: Double?) -> DailyMetric {
        DailyMetric(day: day(8), restingHeartRate: resting, hrv: logHRV.map { exp($0) })
    }

    @Test func aNormalDayWithAPerfectNightScores75() {
        let score = RecoveryScore.compute(today: reading(logHRV: 4, resting: 56), baseline: baseline, sleepScore: 100)
        #expect(score == 75)
    }

    @Test func oneDeviationBetterOnEverythingScores100() {
        let score = RecoveryScore.compute(today: reading(logHRV: 4.1, resting: 54), baseline: baseline, sleepScore: 100)
        #expect(score == 100)
    }

    @Test func twoDeviationsWorseAndNoSleepScoresZero() {
        let score = RecoveryScore.compute(today: reading(logHRV: 3.8, resting: 60), baseline: baseline, sleepScore: 0)
        #expect(score == 0)
    }

    @Test func lowerRestingHeartRateIsBetter() throws {
        let low = try #require(RecoveryScore.compute(today: reading(logHRV: 4, resting: 54), baseline: baseline, sleepScore: 80))
        let high = try #require(RecoveryScore.compute(today: reading(logHRV: 4, resting: 58), baseline: baseline, sleepScore: 80))
        #expect(low > high)
    }

    @Test func fewerThanSevenBaselineDaysIsNeutral() {
        let score = RecoveryScore.compute(
            today: reading(logHRV: 3.8, resting: 60),
            baseline: Array(baseline.prefix(6)),
            sleepScore: nil
        )
        #expect(score == 67)
    }

    @Test func aMissingReadingIsNeutralNotZero() {
        let score = RecoveryScore.compute(today: reading(logHRV: nil, resting: 56), baseline: baseline, sleepScore: nil)
        #expect(score == 67)
    }

    @Test func noHeartReadingsMeansNoScore() {
        #expect(RecoveryScore.compute(today: reading(logHRV: nil, resting: nil), baseline: baseline, sleepScore: 90) == nil)
    }

    @Test func aPerfectlySteadyBaselineDoesNotExaggerate() {
        // Every baseline day is identical, so one extra beat must not read as a huge swing:
        // the spread floor makes it one deviation worse, a third of the way up the scale.
        let steady = (0..<8).map { DailyMetric(day: day($0), restingHeartRate: 56, hrv: 50) }
        let today = DailyMetric(day: day(8), restingHeartRate: 57, hrv: 50)
        #expect(RecoveryScore.compute(today: today, baseline: steady, sleepScore: 100) == 67)
    }
}

@Suite struct DisplayRoundingTests {
    @Test func stageRowsAddUpToTheTotalShown() {
        // 10.4 min per stage is 31.2 min in total, but three rows reading "10m" must total "30m".
        let night = night(1, core: 10.4, deep: 10.4, rem: 10.4)
        let rows = [SleepStage.core, .deep, .rem].map { night.displayMinutes(in: $0) }
        #expect(rows == [10, 10, 10])
        #expect(night.displayAsleepMinutes == rows.reduce(0, +))
    }
}

private nonisolated struct StubProvider: HealthDataProviding {
    var nights: [SleepNight] = []
    var metrics: [DailyMetric] = []
    var error: HealthError?

    func requestAuthorization() async throws {
        if let error { throw error }
    }

    func sleepNights(days: Int) async throws -> [SleepNight] { nights }
    func dailyMetrics(days: Int) async throws -> [DailyMetric] { metrics }
}

@Suite @MainActor struct HealthViewModelTests {
    @Test func loadDerivesLastNightAndToday() async {
        let model = HealthViewModel(provider: MockProvider())
        await model.load()
        #expect(model.phase == .loaded)
        #expect(model.lastNight != nil)
        #expect((0...100).contains(model.lastNightScore))
        #expect(model.today?.steps != nil)
        #expect(model.hasActivity)
        #expect(model.hasMetrics)
        #expect(model.recoveryScore.map { (0...100).contains($0) } == true)
        #expect(model.today?.strain != nil)
        #expect(model.strainAverage != nil)
    }

    @Test func stepsWithoutSleepStillCountAsActivity() async {
        // An iPhone without a Watch: steps, but no sleep.
        let model = HealthViewModel(provider: StubProvider(metrics: [DailyMetric(day: day(1), steps: 4_000)]))
        await model.load()
        #expect(model.phase == .loaded)
        #expect(model.lastNight == nil)
        #expect(model.hasActivity)
        #expect(model.today?.steps == 4_000)
        #expect(model.recoveryScore == nil)
        #expect(model.strainAverage == nil)
    }

    @Test func heartDataAloneIsNotActivity() async {
        let model = HealthViewModel(provider: StubProvider(metrics: [DailyMetric(day: day(1), hrv: 50)]))
        await model.load()
        #expect(!model.hasActivity)
        #expect(model.hasMetrics)
    }

    @Test func noDataMeansNothingToShow() async {
        let model = HealthViewModel(provider: MockProvider(isEmpty: true))
        await model.load()
        #expect(model.phase == .loaded)
        #expect(model.lastNight == nil)
        #expect(!model.hasActivity)
        #expect(!model.hasMetrics)
    }

    @Test func authorizationFailureIsReported() async {
        let model = HealthViewModel(provider: StubProvider(error: .unavailable))
        await model.load()
        #expect(model.phase == .failed(HealthError.unavailable.localizedDescription))
    }
}

@Suite struct MockProviderTests {
    @Test func everyDayHasActivity() async throws {
        let metrics = try await MockProvider().dailyMetrics(days: 30)
        #expect(metrics.count == 30)
        #expect(metrics.allSatisfy { $0.steps != nil && $0.activeEnergy != nil && $0.exerciseMinutes != nil })
    }

    @Test func aDayAlwaysProducesTheSameNight() async throws {
        let provider = MockProvider(now: day(40).addingTimeInterval(9 * 3600), calendar: utc)
        let week = try await provider.sleepNights(days: 7)
        let month = try await provider.sleepNights(days: 30)
        #expect(week.count == 7)
        #expect(week == Array(month.suffix(7)))
        #expect(try await provider.dailyMetrics(days: 7).count == 7)
    }

    @Test func emptyMockReturnsNothing() async throws {
        let provider = MockProvider(isEmpty: true)
        #expect(try await provider.sleepNights(days: 30).isEmpty)
        #expect(try await provider.dailyMetrics(days: 30).isEmpty)
    }
}

@Suite struct NightBuilderTests {
    private func segment(_ stage: SleepStage, _ startHour: Double, _ endHour: Double, source: String = "watch") -> SleepSegment {
        // Hours from midnight of day(1); negative is the evening before.
        SleepSegment(stage: stage,
                     start: day(1).addingTimeInterval(startHour * 3600),
                     end: day(1).addingTimeInterval(endHour * 3600),
                     source: source)
    }

    @Test func windowRunsFrom6pmToNoon() {
        let window = NightBuilder.window(for: day(1), calendar: utc)
        #expect(window.start == day(1).addingTimeInterval(-6 * 3600))
        #expect(window.end == day(1).addingTimeInterval(12 * 3600))
    }

    @Test func segmentsAreClippedToTheWindowAndNapsAreDropped() {
        let segments = [
            segment(.core, -7, -5),   // 5pm–7pm: only 6pm–7pm counts
            segment(.core, 11.5, 13), // 11:30am–1pm: only until noon counts
            segment(.core, 14, 15),   // afternoon nap: outside the window
        ]
        let nights = NightBuilder.nights(from: segments, days: [day(1)], calendar: utc)
        #expect(nights.count == 1)
        #expect(nights.first?.asleepMinutes == 90)
    }

    @Test func eveningSleepBelongsToTheNextDay() {
        let segments = [segment(.core, 22, 30)] // 10pm on day 1 to 6am on day 2
        let nights = NightBuilder.nights(from: segments, days: [day(1), day(2)], calendar: utc)
        #expect(nights.map(\.day) == [day(2)])
        #expect(nights.first?.asleepMinutes == 480)
    }

    @Test func daysWithoutSleepProduceNoNight() {
        let awakeOnly = [segment(.awake, -1, 1)]
        #expect(NightBuilder.nights(from: awakeOnly, days: [day(1)], calendar: utc).isEmpty)
    }

    @Test func stagedSourceWinsWhereSourcesOverlap() {
        let segments = [
            segment(.unspecified, -1.5, 7.5, source: "phone"), // 10:30pm–7:30am
            segment(.core, -1, 3),                              // watch, 11pm–3am
            segment(.deep, 3, 5),
            segment(.rem, 5, 7),
        ]
        let kept = NightBuilder.dedupe(segments)
        let night = SleepNight(day: day(1), segments: kept)
        // 9h in total, not 9h + 8h: the phone only fills the half hours the watch missed.
        #expect(night.asleepMinutes == 540)
        #expect(night.minutes(in: .unspecified) == 60)
        #expect(night.minutes(in: .core) == 240)
        #expect(night.minutes(in: .deep) == 120)
        #expect(night.minutes(in: .rem) == 120)
    }

    @Test func duplicateAndOverlappingSegmentsFromOneSourceCountOnce() {
        let segments = [segment(.core, 0, 4), segment(.core, 0, 4), segment(.core, 3, 6)]
        let kept = NightBuilder.dedupe(segments)
        #expect(kept.reduce(0) { $0 + $1.minutes } == 360)
        for (earlier, later) in zip(kept, kept.dropFirst()) {
            #expect(earlier.end <= later.start)
        }
    }
}
