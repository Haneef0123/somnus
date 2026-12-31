import Foundation

/// Where sleep and health data comes from: `HealthKitProvider` on a device,
/// `MockProvider` in Previews, the Simulator and tests.
nonisolated protocol HealthDataProviding: Sendable {
    func requestAuthorization() async throws
    /// Nights for the last `days` days, oldest first. Days without sleep are left out.
    func sleepNights(days: Int) async throws -> [SleepNight]
    /// One entry per day for the last `days` days, oldest first.
    func dailyMetrics(days: Int) async throws -> [DailyMetric]
}

nonisolated enum HealthError: LocalizedError {
    case unavailable

    var errorDescription: String? {
        String(localized: "Health data isn't available on this device.")
    }
}
