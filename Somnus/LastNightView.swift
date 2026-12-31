import Charts
import SwiftUI

struct LastNightView: View {
    let model: HealthViewModel

    var body: some View {
        NavigationStack {
            LoadStateView(model: model, isEmpty: model.lastNight == nil, emptyTitle: "No sleep data") {
                ScrollView {
                    if let night = model.lastNight {
                        VStack(spacing: 16) {
                            Text(night.day, format: .dateTime.weekday(.wide).day().month(.wide))
                                .font(.headline)
                            ProgressRing(
                                progress: Double(model.lastNightScore) / 100,
                                value: model.lastNightScore.formatted(),
                                caption: "Sleep score"
                            )
                            .accessibilityLabel("Sleep score")
                            .accessibilityValue("\(model.lastNightScore) out of 100")
                            SleepSummaryCard(night: night)
                            StagesCard(night: night)
                            RecoveryCard(
                                score: model.recoveryScore,
                                restingHeartRate: model.lastNightMetric?.restingHeartRate,
                                hrv: model.lastNightMetric?.hrv
                            )
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("Last Night")
        }
    }
}

private struct SleepSummaryCard: View {
    let night: SleepNight

    var body: some View {
        GroupBox("Sleep") {
            MetricRow(title: "Total sleep", value: Format.duration(minutes: night.displayAsleepMinutes))
            if let bedtime = night.bedtime, let wakeTime = night.wakeTime, bedtime < wakeTime {
                MetricRow(
                    title: "Bedtime to wake",
                    // Formatted separately: a range that crosses midnight would print both dates.
                    value: "\(bedtime.formatted(date: .omitted, time: .shortened)) – \(wakeTime.formatted(date: .omitted, time: .shortened))"
                )
            }
        }
    }
}

private struct StagesCard: View {
    let night: SleepNight

    private struct Slice: Identifiable {
        let stage: SleepStage
        let minutes: Double
        var id: SleepStage { stage }
    }

    var body: some View {
        // Fixed order (core, deep, REM, awake); stages the night doesn't have are left out,
        // so a night without stage data shows a single "Asleep" bar.
        let slices = SleepStage.allCases
            .map { Slice(stage: $0, minutes: night.displayMinutes(in: $0)) }
            .filter { $0.minutes > 0 }
        let spoken = slices
            .map { "\(String(localized: $0.stage.title)) \(Format.duration(minutes: $0.minutes, spoken: true))" }
            .formatted(.list(type: .and))

        GroupBox("Stages") {
            Chart(slices) { slice in
                BarMark(x: .value("Minutes", slice.minutes))
                    .foregroundStyle(slice.stage.color)
            }
            .chartXAxis(.hidden)
            .chartXScale(domain: 0...max(slices.reduce(0) { $0 + $1.minutes }, 1))
            .frame(height: 24)
            .clipShape(.capsule)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Sleep stages")
            .accessibilityValue(spoken)

            ForEach(slices) { slice in
                HStack {
                    Circle()
                        .fill(slice.stage.color)
                        .frame(width: 12, height: 12)
                        .accessibilityHidden(true)
                    MetricRow(title: slice.stage.title, value: Format.duration(minutes: slice.minutes))
                }
            }
        }
    }
}

private struct RecoveryCard: View {
    let score: Int?
    let restingHeartRate: Double?
    let hrv: Double?

    var body: some View {
        GroupBox("Recovery") {
            if let score {
                MetricRow(title: "Recovery score", value: String(localized: "\(score) out of 100"))
                // The row above already says the value; the bar is the same number drawn.
                ProgressView(value: Double(score), total: 100)
                    .accessibilityHidden(true)
            }
            MetricRow(title: "Resting heart rate", value: Format.metric(restingHeartRate, unit: "bpm"))
            MetricRow(title: "Heart rate variability", value: Format.metric(hrv, unit: "ms"))
            Text("Recovery compares your HRV and resting heart rate with your own last 30 days, and adds last night's sleep. It is a guide, not medical advice.")
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview("Loaded") {
    let model = HealthViewModel(provider: MockProvider())
    LastNightView(model: model)
        .tint(.somnusAccent)
        .task { await model.load() }
}

#Preview("Empty") {
    let model = HealthViewModel(provider: MockProvider(isEmpty: true))
    LastNightView(model: model)
        .tint(.somnusAccent)
        .task { await model.load() }
}
