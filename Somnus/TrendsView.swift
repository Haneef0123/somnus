import Charts
import SwiftUI

struct TrendsView: View {
    let model: HealthViewModel
    @State private var range = 7

    var body: some View {
        NavigationStack {
            LoadStateView(
                model: model,
                isEmpty: model.nights.isEmpty && !model.hasMetrics,
                emptyTitle: "No data yet"
            ) {
                // Metrics hold one entry per day, so the last `range` of them is the period.
                let metrics = model.metrics.suffix(range)
                let firstDay = metrics.first?.day ?? .distantPast
                ScrollView {
                    VStack(spacing: 16) {
                        Picker("Period", selection: $range) {
                            Text("7 days").tag(7)
                            Text("30 days").tag(30)
                        }
                        .pickerStyle(.segmented)

                        TrendChart(
                            title: "Sleep duration",
                            unit: .hours,
                            points: model.nights.filter { $0.day >= firstDay }.map {
                                TrendPoint(day: $0.day, value: $0.asleepMinutes / 60)
                            }
                        )
                        TrendChart(
                            title: "Heart rate variability",
                            unit: .milliseconds,
                            points: metrics.compactMap { metric in
                                metric.hrv.map { TrendPoint(day: metric.day, value: $0) }
                            }
                        )
                        TrendChart(
                            title: "Resting heart rate",
                            unit: .beatsPerMinute,
                            points: metrics.compactMap { metric in
                                metric.restingHeartRate.map { TrendPoint(day: metric.day, value: $0) }
                            }
                        )
                        TrendChart(
                            title: "Steps",
                            unit: .steps,
                            points: metrics.compactMap { metric in
                                metric.steps.map { TrendPoint(day: metric.day, value: $0) }
                            }
                        )
                        TrendChart(
                            title: "Strain",
                            unit: .points,
                            points: metrics.compactMap { metric in
                                metric.strain.map { TrendPoint(day: metric.day, value: $0) }
                            }
                        )
                    }
                    .padding()
                }
            }
            .navigationTitle("Trends")
        }
    }
}

private struct TrendPoint: Identifiable, Equatable {
    let day: Date
    let value: Double
    var id: Date { day }
}

private enum TrendUnit {
    case hours, milliseconds, beatsPerMinute, steps, points

    /// Totals (sleep, steps, strain) are bars from zero; rates are lines.
    var isBar: Bool { self == .hours || self == .steps || self == .points }

    func text(_ value: Double, spoken: Bool = false) -> String {
        let whole = Int(value.rounded())
        return switch self {
        case .hours: Format.duration(minutes: value * 60, spoken: spoken)
        case .milliseconds: spoken ? String(localized: "\(whole) milliseconds") : String(localized: "\(whole) ms")
        case .beatsPerMinute: spoken ? String(localized: "\(whole) beats per minute") : String(localized: "\(whole) bpm")
        case .steps: String(localized: "\(whole.formatted()) steps")
        case .points: String(localized: "\(whole.formatted()) points")
        }
    }

    /// Short y-axis label that still carries the unit where a bare number would be unclear.
    func axisText(_ value: Double) -> String {
        switch self {
        case .hours: String(localized: "\(Int(value))h")
        case .steps, .points: value.formatted(.number.notation(.compactName))
        case .milliseconds, .beatsPerMinute: value.formatted()
        }
    }
}

/// Bar or line chart of one value per day, with an average rule.
private struct TrendChart: View {
    let title: LocalizedStringResource
    let unit: TrendUnit
    let points: [TrendPoint]
    @ScaledMetric private var height = 180.0

    var body: some View {
        GroupBox {
            if let lowest = points.map(\.value).min(), let highest = points.map(\.value).max() {
                let average = points.reduce(0) { $0 + $1.value } / Double(points.count)
                // Lines get headroom above and below so the extreme points don't sit on the
                // plot edge; bars always start at zero.
                let headroom = max((highest - lowest) * 0.15, 1)
                let domain = unit.isBar ? 0...(highest * 1.15) : (lowest - headroom)...(highest + headroom)
                // About four evenly spaced date labels, always starting at the first day.
                let labelStep = max(Int((Double(points.count) / 4).rounded(.up)), 1)
                let labelDays = stride(from: 0, to: points.count, by: labelStep).map { points[$0].day }

                Text("Average \(unit.text(average))")
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Chart {
                    ForEach(points) { point in
                        if unit.isBar {
                            BarMark(x: .value("Day", point.day, unit: .day), y: .value("Value", point.value))
                        } else {
                            LineMark(x: .value("Day", point.day, unit: .day), y: .value("Value", point.value))
                            PointMark(x: .value("Day", point.day, unit: .day), y: .value("Value", point.value))
                        }
                    }
                    RuleMark(y: .value("Average", average))
                        .foregroundStyle(.primary)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
                .chartYScale(domain: domain)
                .chartXAxis {
                    AxisMarks(values: labelDays) {
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                            .foregroundStyle(Color.primary)
                    }
                }
                .chartYAxis {
                    AxisMarks { mark in
                        AxisGridLine()
                        AxisValueLabel {
                            if let number = mark.as(Double.self) {
                                Text(unit.axisText(number))
                            }
                        }
                        .foregroundStyle(Color.primary)
                    }
                }
                .frame(height: height)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(title))
                .accessibilityValue(
                    "\(points.count) days. Average \(unit.text(average, spoken: true)), lowest \(unit.text(lowest, spoken: true)), highest \(unit.text(highest, spoken: true))."
                )
            } else {
                Text("No data for this period")
                    .frame(maxWidth: .infinity, minHeight: height)
            }
        } label: {
            Text(title)
        }
    }
}

#Preview("Loaded") {
    let model = HealthViewModel(provider: MockProvider())
    TrendsView(model: model)
        .tint(.somnusAccent)
        .task { await model.load() }
}

#Preview("Empty") {
    let model = HealthViewModel(provider: MockProvider(isEmpty: true))
    TrendsView(model: model)
        .tint(.somnusAccent)
        .task { await model.load() }
}
