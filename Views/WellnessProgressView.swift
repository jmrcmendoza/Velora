import SwiftUI
import Charts

struct WellnessProgressView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var isLoading = false

    private var week: WeeklyWellnessSummary { WeeklyWellnessSummary() }
    private var meals: [MealRecord] { appState.recentMealRecords.filter { week.contains($0.capturedAt) } }
    private var workouts: [WorkoutMemoryEntry] { appState.recentWorkoutEntries.filter { week.contains($0.log.loggedAt) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your week, at your pace")
                            .font(.title2.bold())
                            .foregroundStyle(BrandColors.evergreen)
                        if let first = week.days.first, let last = week.days.last {
                            Text("\(first.formatted(.dateTime.month(.abbreviated).day())) – \(last.formatted(.dateTime.month(.abbreviated).day()))")
                                .font(.subheadline)
                        }
                        Text("Today is still in progress. Averages use only days with recorded data; missing days are left blank.")
                            .font(.subheadline)
                            .foregroundStyle(BrandColors.charcoal.opacity(0.8))
                        if isLoading { ProgressView("Updating your week") }
                        Text(appState.progressStatus)
                            .font(.caption)
                            .foregroundStyle(BrandColors.charcoal.opacity(0.75))
                    }
                    .panelStyle()
                    SectionPanel(title: "Meals and movement", subtitle: "Your Velora journal for the last seven days.") {
                        MetricRow(label: "Meals saved", value: meals.count.formatted())
                        MetricRow(label: "Days with meals", value: Set(meals.map { Calendar.current.startOfDay(for: $0.capturedAt) }).count.formatted())
                        MetricRow(label: "Workouts completed", value: workouts.filter { $0.log.status == .completed }.count.formatted())
                        MetricRow(label: "Partially completed", value: workouts.filter { $0.log.status == .partial }.count.formatted())
                        MetricRow(label: "Workouts skipped", value: workouts.filter { $0.log.status == .skipped }.count.formatted())
                        MetricRow(label: "Minutes logged", value: workouts.filter { $0.log.status != .skipped }.reduce(0) { $0 + $1.log.actualDurationMinutes }.formatted())
                        if meals.isEmpty && workouts.isEmpty {
                            Text("Your saved meals and workout reflections will appear here. Start with a manageable day.")
                                .font(.subheadline)
                                .foregroundStyle(BrandColors.charcoal.opacity(0.8))
                        }
                    }
                    trendSection("Steps", points: appState.healthTrends.steps, unit: "steps", decimals: 0)
                    trendSection("Movement", points: appState.healthTrends.exercise, unit: "min", decimals: 0)
                    trendSection("Sleep", points: appState.healthTrends.sleep, unit: "hr", decimals: 1)
                    if let latest = workouts.sorted(by: { $0.log.loggedAt > $1.log.loggedAt }).first {
                        let reflection = WorkoutLogSummary.make(for: latest.log)
                        SectionPanel(title: reflection.title, subtitle: "From your latest workout reflection.") {
                            Text(reflection.message).font(.body)
                            Text(reflection.nextStep).font(.subheadline.weight(.medium))
                        }
                    } else {
                        SectionPanel(title: "One useful next step") {
                            Text("Choose one small action that fits today: save a meal, take a short walk, or make time to wind down. Your next review will have more context.")
                                .font(.body)
                        }
                    }
                    Button("Refresh this review") { Task { await refresh() } }
                        .buttonStyle(SecondaryCapsuleButtonStyle())
                        .disabled(isLoading)
                }
                .padding(20)
                .foregroundStyle(BrandColors.charcoal)
            }
            .background(BrandBackground())
            .navigationTitle("Weekly review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            .task { await refresh() }
            .refreshable { await refresh() }
        }
    }

    private func trendSection(_ title: String, points: [HealthMetricTrendPoint], unit: String, decimals: Int) -> some View {
        let samples = week.samples(points.map { .init(date: $0.date, value: $0.value) })
        let average = week.average(samples)
        return SectionPanel(title: title, subtitle: average.map { "Average \($0.formatted(.number.precision(.fractionLength(decimals)))) \(unit) · \(samples.count) recorded \(samples.count == 1 ? "day" : "days")" } ?? "No recorded days this week") {
            if samples.isEmpty {
                Label("No Apple Health data for this period", systemImage: "chart.bar.xaxis")
                    .font(.subheadline)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.75))
            } else {
                Chart {
                    ForEach(samples, id: \.date) { sample in
                        BarMark(x: .value("Day", sample.date, unit: .day), y: .value(title, sample.value))
                            .foregroundStyle(BrandColors.violet)
                            .cornerRadius(4)
                            .accessibilityLabel(sample.date.formatted(.dateTime.weekday(.wide)))
                            .accessibilityValue("\(sample.value.formatted(.number.precision(.fractionLength(decimals)))) \(unit)")
                    }
                }
                .chartXScale(domain: (week.days.first ?? .now)...(Calendar.current.date(byAdding: .day, value: 1, to: week.days.last ?? .now) ?? .now))
                .chartYScale(domain: .automatic(includesZero: true))
                .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
                .frame(height: 160)
                DisclosureGroup("Daily values") {
                    VStack(spacing: 10) {
                        ForEach(week.days, id: \.self) { day in
                            MetricRow(label: day.formatted(.dateTime.weekday(.wide)), value: samples.first(where: { Calendar.current.isDate($0.date, inSameDayAs: day) }).map { "\($0.value.formatted(.number.precision(.fractionLength(decimals)))) \(unit)" } ?? "No data")
                        }
                    }.padding(.top, 12)
                }
            }
        }
    }

    private func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        await appState.refreshHealthSnapshot()
        await appState.loadProgressData()
    }
}
