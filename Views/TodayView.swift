import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var appState: AppState
    @State private var isShowingMealReview = false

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
                await appState.refreshMeals()
                await appState.refreshDailyCoach()
            }
            .sheet(isPresented: $isShowingMealReview) {
                MealCaptureFlowView()
                    .environmentObject(appState)
            }
            .toolbar {
                Button {
                    Task {
                        await appState.refreshHealthSnapshot()
                        await appState.refreshMeals()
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
                Label(appState.healthDataState.headerStatusText, systemImage: appState.healthDataState.systemImage)
                Spacer()
                if appState.healthDataState.showsUpdatedTime {
                    Text(appState.healthSnapshot.date.formatted(date: .omitted, time: .shortened))
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(appState.healthDataState.tint.opacity(0.86))
        }
        .panelStyle()
    }

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Quick actions")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ActionButton(title: "Scan Meal", systemImage: "camera.fill", subtitle: "Estimate and review") {
                    isShowingMealReview = true
                }
                ActionButton(title: "Diet Coach", systemImage: "fork.knife", subtitle: "Food guidance")
                ActionButton(title: "Workout Coach", systemImage: "figure.strengthtraining.traditional", subtitle: "Movement ideas")
                ActionButton(title: "Check-In", systemImage: "slider.horizontal.3", subtitle: "Add context")
            }
        }
    }

    private var healthSummary: some View {
        let snapshot = appState.healthSnapshot
        let mealTotals = appState.todayMealTotals

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                sectionTitle("Your day so far")
                Spacer()
                Text(appState.healthDataState.summaryStatusText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(appState.healthDataState.tint)
            }

            if let message = appState.healthDataState.detailText {
                Text(message)
                    .font(.footnote)
                    .lineSpacing(2)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.66))
                    .fixedSize(horizontal: false, vertical: true)
            }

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

            SectionPanel(title: "Meals today", subtitle: appState.mealSubtitle) {
                MetricRow(label: "Calories", value: "\(Int(mealTotals.caloriesKcal)) kcal")
                MetricRow(label: "Protein", value: "\(Int(mealTotals.proteinG)) g")
                MetricRow(label: "Carbs", value: "\(Int(mealTotals.carbsG)) g")
                MetricRow(label: "Fat", value: "\(Int(mealTotals.fatG)) g")

                if appState.hasSavedMealsToday {
                    Divider()
                        .overlay(BrandColors.sage.opacity(0.45))

                    ForEach(appState.mealRecords.prefix(3)) { meal in
                        MetricRow(
                            label: meal.finalUserEditedValues.mealName,
                            value: "\(Int(meal.finalUserEditedValues.caloriesKcal)) kcal"
                        )
                    }
                }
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

private extension AppState {
    var mealSubtitle: String {
        if hasSavedMealsToday {
            return "Saved meals for today. \(mealSyncStatus)"
        }

        return healthDataState.mealSubtitle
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

private extension HealthDataState {
    var headerStatusText: String {
        switch self {
        case .sample:
            "Sample day shown"
        case .refreshing:
            "Reading Apple Health"
        case .appleHealth:
            "Updated from Apple Health"
        case .unavailable:
            "Apple Health unavailable"
        }
    }

    var summaryStatusText: String {
        switch self {
        case .sample:
            "Sample"
        case .refreshing:
            "Updating"
        case .appleHealth:
            "From Apple Health"
        case .unavailable:
            "Needs attention"
        }
    }

    var detailText: String? {
        switch self {
        case .sample:
            "These are example values until Velora can read today’s Apple Health data."
        case .refreshing:
            "Velora is checking your allowed Apple Health data for today."
        case .appleHealth:
            nil
        case .unavailable(let message):
            message
        }
    }

    var mealSubtitle: String {
        switch self {
        case .appleHealth:
            "Logged nutrition from meal review and Apple Health."
        case .refreshing:
            "Updating meal totals from Apple Health."
        case .sample, .unavailable:
            "Example nutrition totals shown until real data is available."
        }
    }

    var systemImage: String {
        switch self {
        case .sample:
            "info.circle"
        case .refreshing:
            "arrow.triangle.2.circlepath"
        case .appleHealth:
            "heart.text.square"
        case .unavailable:
            "exclamationmark.circle"
        }
    }

    var tint: Color {
        switch self {
        case .sample, .refreshing:
            BrandColors.violet
        case .appleHealth:
            BrandColors.evergreen
        case .unavailable:
            BrandColors.gold
        }
    }

    var showsUpdatedTime: Bool {
        if case .appleHealth = self {
            return true
        }

        return false
    }
}

#Preview {
    TodayView()
        .environmentObject(AppState())
}
