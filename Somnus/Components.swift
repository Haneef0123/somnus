import SwiftUI

// Contrast: all text uses `.primary`. The system `.secondary` grey is only about 3.5:1 on a
// light background, below the 4.5:1 this app holds itself to.

extension Color {
    /// Indigo with at least 4.5:1 against the system backgrounds in both appearances.
    static let somnusAccent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.65, green: 0.71, blue: 0.99, alpha: 1) // #A5B4FC
            : UIColor(red: 0.26, green: 0.22, blue: 0.79, alpha: 1) // #4338CA
    })
}

extension SleepStage {
    var title: LocalizedStringResource {
        switch self {
        case .core: "Core"
        case .deep: "Deep"
        case .rem: "REM"
        case .awake: "Awake"
        case .unspecified: "Asleep"
        }
    }

    /// Mid-luminance colours: at least 3:1 against both the light and the dark card background.
    /// Colour is never the only cue; every stage is also listed by name with its duration.
    var color: Color {
        switch self {
        case .core: Color(red: 0.05, green: 0.62, blue: 0.56)
        case .deep: Color(red: 0.37, green: 0.36, blue: 0.90)
        case .rem: Color(red: 0.84, green: 0.20, blue: 0.52)
        case .awake: Color(red: 0.76, green: 0.34, blue: 0.05)
        case .unspecified: Color(red: 0.42, green: 0.45, blue: 0.50)
        }
    }
}

/// Filled button whose label flips with the appearance, so it keeps its contrast on the
/// dark-mode accent (a system prominent button always uses white text).
struct ProminentButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color(.systemBackground))
            .padding(.vertical, 14)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
            .background(.tint, in: .capsule)
            .opacity(configuration.isPressed || !isEnabled ? 0.6 : 1)
    }
}

/// Title on the left, value on the right; stacks when large text no longer fits on one line.
struct MetricRow: View {
    let title: LocalizedStringResource
    let value: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Text(title)
                Spacer()
                Text(value).fontWeight(.semibold)
            }
            VStack(alignment: .leading) {
                Text(title)
                Text(value).fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A ring that fills with `progress` (0 to 1) around a large value and a caption.
/// One VoiceOver element: callers add the label and value that say what it means.
struct ProgressRing: View {
    let progress: Double
    let value: String
    let caption: LocalizedStringResource
    @ScaledMetric(relativeTo: .largeTitle) private var diameter = 200.0
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize = 64.0

    var body: some View {
        ZStack {
            Circle()
                .stroke(.quaternary, lineWidth: 18)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(.tint, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(value)
                    .font(.system(size: numberSize, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.4)
                    .lineLimit(1)
                Text(caption)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
            }
            .padding(28)
        }
        // Capped so the ring still fits the narrowest iPhone at the largest text sizes.
        .frame(width: min(diameter, 300), height: min(diameter, 300))
        .padding(.vertical, 8)
        .accessibilityElement(children: .ignore)
    }
}

/// Loading, error and empty states shared by all tabs. Shows `content` once there is data.
/// Each screen decides what "empty" means for it.
struct LoadStateView<Content: View>: View {
    let model: HealthViewModel
    let isEmpty: Bool
    let emptyTitle: LocalizedStringResource
    @ViewBuilder let content: Content
    @Environment(\.openURL) private var openURL

    var body: some View {
        switch model.phase {
        case .loading:
            ProgressView("Loading your data…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded where isEmpty:
            ContentUnavailableView {
                Label {
                    Text(emptyTitle)
                } icon: {
                    Image(systemName: "moon.zzz")
                }
            } description: {
                Text("Somnus can't see this data. Either none has been recorded yet, or Health access is turned off. To allow it, open Settings, then Health, then Data Access & Devices.")
                    .foregroundStyle(.primary)
            } actions: {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                .buttonStyle(ProminentButtonStyle())
                Button("Try Again") {
                    Task { await model.load() }
                }
                .buttonStyle(.bordered)
            }
        case .failed(let message):
            ContentUnavailableView {
                Label("Couldn't load your data", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message).foregroundStyle(.primary)
            } actions: {
                Button("Try Again") {
                    Task { await model.load() }
                }
                .buttonStyle(ProminentButtonStyle())
            }
        case .loaded:
            content
        }
    }
}
