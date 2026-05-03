import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    guidanceCard
                    quickActions
                    healthSummary
                    coachCards
                }
                .padding(20)
            }
            .background(BrandColors.ivory.ignoresSafeArea())
            .navigationTitle("Today")
            .toolbar {
                Button("Settings") {}
                    .foregroundStyle(BrandColors.evergreen)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your daily wellness, made clearer.")
                .font(.title2.weight(.semibold))
                .foregroundStyle(BrandColors.evergreen)
            Text("Health data syncs automatically. Check-ins capture what Apple Health cannot know.")
                .font(.subheadline)
                .foregroundStyle(BrandColors.charcoal.opacity(0.7))
        }
    }

    private var guidanceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Daily Guidance")
                .font(.headline)
            Text("You are trending steadily today. Keep meals simple, add movement where it fits, and avoid turning the day into a project.")
                .font(.body)
                .foregroundStyle(BrandColors.charcoal.opacity(0.78))
        }
        .panelStyle()
    }

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Quick Actions")
                .font(.headline)
                .foregroundStyle(BrandColors.charcoal)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ActionButton(title: "Scan Meal", systemImage: "camera.fill")
                ActionButton(title: "Diet Coach", systemImage: "fork.knife")
                ActionButton(title: "Workout Coach", systemImage: "figure.strengthtraining.traditional")
                ActionButton(title: "Daily Check-In", systemImage: "slider.horizontal.3")
            }
        }
    }

    private var healthSummary: some View {
        let snapshot = appState.healthSnapshot

        return SectionPanel(title: "Health Sync") {
            MetricRow(label: "Steps", value: snapshot.steps.formatted())
            MetricRow(label: "Active energy", value: "\(Int(snapshot.activeEnergyKcal)) kcal")
            MetricRow(label: "Exercise", value: "\(snapshot.exerciseMinutes) min")
            MetricRow(label: "Sleep", value: snapshot.sleepHours.map { "\($0.formatted(.number.precision(.fractionLength(1)))) hr" } ?? "Unavailable")
            MetricRow(label: "Logged meals", value: "\(Int(snapshot.dietaryTotals.caloriesKcal)) kcal")
        }
    }

    private var coachCards: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Coach Cards")
                .font(.headline)
                .foregroundStyle(BrandColors.charcoal)
            ForEach(appState.coachCards) { card in
                VStack(alignment: .leading, spacing: 8) {
                    Text(card.title)
                        .font(.headline)
                    Text(card.summary)
                        .font(.subheadline)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.75))
                    Text(card.action)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(BrandColors.evergreen)
                }
                .panelStyle()
            }
        }
    }
}

#Preview {
    TodayView()
        .environmentObject(AppState())
}

