import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    quickActions
                    healthSummary
                    coachCards
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            }
            .background(BrandBackground())
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                await appState.refreshHealthSnapshot()
                await appState.refreshDailyCoach()
            }
            .toolbar {
                Button {
                    Task {
                        await appState.refreshHealthSnapshot()
                        await appState.refreshDailyCoach()
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .foregroundStyle(BrandColors.evergreen)
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 14) {
                VeloraMark(size: 50)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Today")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(BrandColors.violet)
                    Text("Your daily wellness, made clearer.")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(BrandColors.evergreen)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text("You are trending steadily today. Keep meals simple, add movement where it fits, and avoid turning the day into a project.")
                .font(.callout)
                .lineSpacing(2)
                .foregroundStyle(BrandColors.charcoal.opacity(0.76))

            HStack(spacing: 8) {
                Label(appState.healthSyncStatus, systemImage: "heart.text.square")
                Spacer()
                Text(appState.healthSnapshot.date.formatted(date: .omitted, time: .shortened))
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(BrandColors.evergreen.opacity(0.82))
        }
        .panelStyle()
    }

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Quick actions")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ActionButton(title: "Scan Meal", systemImage: "camera.fill", subtitle: "Estimate and review")
                ActionButton(title: "Diet Coach", systemImage: "fork.knife", subtitle: "Food guidance")
                ActionButton(title: "Workout Coach", systemImage: "figure.strengthtraining.traditional", subtitle: "Movement ideas")
                ActionButton(title: "Check-In", systemImage: "slider.horizontal.3", subtitle: "Add context")
            }
        }
    }

    private var healthSummary: some View {
        let snapshot = appState.healthSnapshot

        return VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Health sync")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                StatTile(title: "Steps", value: snapshot.steps.formatted(), systemImage: "figure.walk")
                StatTile(title: "Active energy", value: "\(Int(snapshot.activeEnergyKcal)) kcal", systemImage: "flame")
                StatTile(title: "Exercise", value: "\(snapshot.exerciseMinutes) min", systemImage: "timer")
                StatTile(
                    title: "Sleep",
                    value: snapshot.sleepHours.map { "\($0.formatted(.number.precision(.fractionLength(1)))) hr" } ?? "Unavailable",
                    systemImage: "moon"
                )
            }

            SectionPanel(title: "Meals today", subtitle: "Logged nutrition from meal review and Apple Health.") {
                MetricRow(label: "Calories", value: "\(Int(snapshot.dietaryTotals.caloriesKcal)) kcal")
                MetricRow(label: "Protein", value: "\(Int(snapshot.dietaryTotals.proteinG)) g")
                MetricRow(label: "Carbs", value: "\(Int(snapshot.dietaryTotals.carbsG)) g")
                MetricRow(label: "Fat", value: "\(Int(snapshot.dietaryTotals.fatG)) g")
            }
        }
    }

    private var coachCards: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionTitle("Coach cards")
                Spacer()
                Text(appState.coachSyncStatus)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(BrandColors.violet)
            }

            ForEach(appState.coachCards) { card in
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 12) {
                        BrandIconBadge(systemImage: card.type.systemImage)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(card.title)
                                .font(.headline)
                                .foregroundStyle(BrandColors.charcoal)
                            Text(card.summary)
                                .font(.subheadline)
                                .lineSpacing(2)
                                .foregroundStyle(BrandColors.charcoal.opacity(0.72))
                        }
                    }

                    Divider()
                        .overlay(BrandColors.sage.opacity(0.45))

                    Text(card.action)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(BrandColors.evergreen)
                }
                .panelStyle()
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.headline.weight(.semibold))
            .foregroundStyle(BrandColors.charcoal)
    }
}

private extension CoachCardType {
    var systemImage: String {
        switch self {
        case .food:
            "fork.knife"
        case .workout:
            "figure.strengthtraining.traditional"
        case .lifestyle:
            "leaf"
        }
    }
}

#Preview {
    TodayView()
        .environmentObject(AppState())
}
