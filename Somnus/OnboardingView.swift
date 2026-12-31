import SwiftUI

struct OnboardingView: View {
    let model: HealthViewModel
    @AppStorage("hasConnected") private var hasConnected = false
    @State private var isConnecting = false
    @State private var errorMessage: String?
    @ScaledMetric(relativeTo: .largeTitle) private var iconSize = 64.0

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: iconSize))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text("Understand your sleep")
                    .font(.largeTitle.bold())
                Text("Somnus reads your sleep, heart rate, HRV and activity from Apple Health and turns each night into one simple score.")
                Text("Your data stays on this iPhone. Somnus never writes to Health.")
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout.weight(.semibold))
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .padding(.top, 64)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            Button(isConnecting ? "Connecting…" : "Connect Health") {
                Task { await connect() }
            }
            .buttonStyle(ProminentButtonStyle())
            .disabled(isConnecting)
            .padding()
        }
    }

    /// Asking is all we can know: HealthKit never says whether reading was allowed.
    /// A denied user lands on the tabs' "No sleep data" state, which links to Settings.
    private func connect() async {
        isConnecting = true
        defer { isConnecting = false }
        do {
            try await model.requestAuthorization()
            hasConnected = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    OnboardingView(model: HealthViewModel(provider: MockProvider()))
        .tint(.somnusAccent)
}
