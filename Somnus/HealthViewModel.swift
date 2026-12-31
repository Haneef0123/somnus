import Foundation
import Observation

/// Loads 30 days once and serves all tabs.
@Observable
final class HealthViewModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    private(set) var phase = Phase.loading
    private(set) var nights: [SleepNight] = []
    private(set) var metrics: [DailyMetric] = []
    // Derived once per load so views read plain stored values.
    private(set) var lastNight: SleepNight?
    private(set) var lastNightScore = 0
    private(set) var lastNightMetric: DailyMetric?
    private(set) var today: DailyMetric?
    /// For the day of the last night, so it sits with that night's HRV and resting heart rate.
    private(set) var recoveryScore: Int?
    /// Average strain over the 7 days before today, for comparison with today's.
    private(set) var strainAverage: Double?
    // "Nothing to show" is per screen: an iPhone without a Watch has steps but no sleep.
    // HealthKit hides read denial, so denied looks exactly like no data.
    private(set) var hasActivity = false
    private(set) var hasMetrics = false

    private let provider: any HealthDataProviding

    init(provider: any HealthDataProviding) {
        self.provider = provider
    }

    func requestAuthorization() async throws {
        try await provider.requestAuthorization()
    }

    func load() async {
        phase = .loading
        do {
            // HealthKit only prompts for types it has not asked about, so this is silent
            // unless an update added data types since the user connected.
            try await provider.requestAuthorization()
            let nights = try await provider.sleepNights(days: 30)
            let metrics = try await provider.dailyMetrics(days: 30)
            self.nights = nights
            self.metrics = metrics
            lastNight = nights.last
            lastNightScore = nights.last.map { SleepScore.compute(night: $0, history: nights) } ?? 0
            lastNightMetric = metrics.first { $0.day == nights.last?.day }
            today = metrics.last
            recoveryScore = lastNightMetric.flatMap { metric in
                RecoveryScore.compute(
                    today: metric,
                    baseline: metrics.filter { $0.day < metric.day },
                    sleepScore: lastNightScore
                )
            }
            let recentStrain = metrics.dropLast().suffix(7).compactMap(\.strain)
            strainAverage = recentStrain.isEmpty ? nil : recentStrain.reduce(0, +) / Double(recentStrain.count)
            hasActivity = metrics.contains { $0.hasActivity }
            hasMetrics = metrics.contains { $0.hasData }
            phase = .loaded
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }
}
