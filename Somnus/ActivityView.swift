import SwiftUI

struct ActivityView: View {
    let model: HealthViewModel

    // shortcut: fixed daily step goal, make it a user setting once the app has settings.
    private static let stepGoal = 10_000.0

    var body: some View {
        NavigationStack {
            LoadStateView(model: model, isEmpty: !model.hasActivity, emptyTitle: "No activity data") {
                // Today can be missing a value (early morning, no Watch); it shows as zero or "No data".
                let steps = model.today?.steps ?? 0
                ScrollView {
                    VStack(spacing: 16) {
                        Text("Today")
                            .font(.headline)
                        ProgressRing(
                            progress: steps / Self.stepGoal,
                            value: Int(steps).formatted(),
                            caption: "of \(Int(Self.stepGoal).formatted()) steps"
                        )
                        .accessibilityLabel("Steps today")
                        .accessibilityValue("\(Int(steps).formatted()) of \(Int(Self.stepGoal).formatted()) step goal")
                        GroupBox("Today") {
                            MetricRow(title: "Active energy", value: Format.metric(model.today?.activeEnergy, unit: "kcal"))
                            MetricRow(title: "Exercise", value: Format.metric(model.today?.exerciseMinutes, unit: "min"))
                            MetricRow(title: "Average heart rate", value: Format.metric(model.today?.heartRate, unit: "bpm"))
                        }
                        GroupBox("Strain") {
                            MetricRow(title: "Today", value: Format.metric(model.today?.strain, unit: "points"))
                            MetricRow(title: "Previous 7 days, average", value: Format.metric(model.strainAverage, unit: "points"))
                            Text(
                                model.today?.strain == nil
                                    ? "Strain needs heart rate data and your date of birth in Health."
                                    : "Each minute scores 1 to 5 points by heart-rate zone, so longer and harder days score higher. Zones are estimated from your age."
                            )
                            .font(.footnote)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("Activity")
        }
    }
}

#Preview("Loaded") {
    let model = HealthViewModel(provider: MockProvider())
    ActivityView(model: model)
        .tint(.somnusAccent)
        .task { await model.load() }
}

#Preview("Empty") {
    let model = HealthViewModel(provider: MockProvider(isEmpty: true))
    ActivityView(model: model)
        .tint(.somnusAccent)
        .task { await model.load() }
}
