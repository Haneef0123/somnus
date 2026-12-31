import SwiftUI

struct RootView: View {
    let model: HealthViewModel
    @AppStorage("hasConnected") private var hasConnected = false

    var body: some View {
        if hasConnected {
            TabView {
                Tab("Last Night", systemImage: "moon.stars.fill") {
                    LastNightView(model: model)
                }
                Tab("Activity", systemImage: "figure.walk") {
                    ActivityView(model: model)
                }
                Tab("Trends", systemImage: "chart.line.uptrend.xyaxis") {
                    TrendsView(model: model)
                }
            }
            .task { await model.load() }
        } else {
            OnboardingView(model: model)
        }
    }
}
