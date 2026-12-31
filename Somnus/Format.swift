import Foundation

nonisolated enum Format {
    /// "7h 42m", or "7 hours, 42 minutes" when `spoken` (for VoiceOver).
    static func duration(minutes: Double, spoken: Bool = false) -> String {
        Duration.seconds((minutes * 60).rounded())
            .formatted(.units(allowed: [.hours, .minutes], width: spoken ? .wide : .narrow))
    }

    /// "56 bpm", or "No data" when the value is missing.
    static func metric(_ value: Double?, unit: LocalizedStringResource) -> String {
        guard let value else { return String(localized: "No data") }
        return "\(Int(value.rounded()).formatted()) \(String(localized: unit))"
    }
}
