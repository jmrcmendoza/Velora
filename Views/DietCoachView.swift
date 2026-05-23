import SwiftUI

struct DietCoachView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState

    private var totals: DietaryTotals {
        appState.todayMealTotals
    }

    private var insights: [DietCoachInsight] {
        appState.dietCoachResult?.insights ?? []
    }

    private var mealSubtitle: String {
        if appState.hasSavedMealsToday {
            return "Saved meals for today. \(appState.mealSyncStatus)"
        }

        switch appState.healthDataState {
        case .appleHealth:
            return "Using Health nutrition until a meal is saved."
        case .refreshing:
            return "Updating meal totals."
        case .sample, .unavailable:
            return "Example nutrition totals shown until real data is available."
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    todayNutrition
                    currentContext
                    coachingPlan
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            }
            .background(BrandBackground())
            .navigationTitle("Diet Coach")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                await appState.refreshDietCoachResult()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundStyle(BrandColors.evergreen)
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            BrandIconBadge(
                systemImage: "fork.knife",
                foregroundColor: .white,
                backgroundColor: BrandColors.evergreen
            )

            VStack(alignment: .leading, spacing: 8) {
                Text("Food guidance for today")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(BrandColors.evergreen)

                Text("Built from your goal, saved meals, Health data, and workout readiness. Velora reuses today's saved guidance instead of calling AI every time.")
                    .font(.callout)
                    .lineSpacing(2)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.74))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .panelStyle()
    }

    private var todayNutrition: some View {
        SectionPanel(title: "Today nutrition", subtitle: mealSubtitle) {
            MetricRow(label: "Calories", value: "\(Int(totals.caloriesKcal)) kcal")
            MetricRow(label: "Protein", value: "\(Int(totals.proteinG)) g")
            MetricRow(label: "Carbs", value: "\(Int(totals.carbsG)) g")
            MetricRow(label: "Fat", value: "\(Int(totals.fatG)) g")
            MetricRow(label: "Fiber", value: "\(Int(totals.fiberG)) g")
            MetricRow(label: "Sugar", value: "\(Int(totals.sugarG)) g")
            MetricRow(label: "Sat. fat", value: "\(Int(totals.saturatedFatG)) g")
            MetricRow(label: "Sodium", value: "\(Int(totals.sodiumMg)) mg")

            if !appState.hasSavedMealsToday {
                Divider()
                    .overlay(BrandColors.sage.opacity(0.45))

                Text("Scan or save a meal when you are ready. The coach gets more useful once today's food has at least one real entry.")
                    .font(.footnote)
                    .lineSpacing(2)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.66))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var currentContext: some View {
        SectionPanel(title: "Current context") {
            MetricRow(label: "Goal", value: appState.profile.targetBodyDirection.rawValue)
            MetricRow(label: "Activity", value: appState.profile.activityLevel.rawValue)
            MetricRow(label: "Steps", value: appState.healthSnapshot.steps.formatted())

            if let checkIn = appState.latestCheckIn {
                MetricRow(label: "Workout readiness", value: checkIn.summaryText)
                if !checkIn.notes.isEmpty {
                    Text(checkIn.notes)
                        .font(.footnote)
                        .lineSpacing(2)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.66))
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("Workout readiness lets the coach adjust for energy, soreness, and available time.")
                    .font(.footnote)
                    .lineSpacing(2)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.66))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var coachingPlan: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Suggested next moves")
                .font(.headline.weight(.semibold))
                .foregroundStyle(BrandColors.charcoal)

            if insights.isEmpty {
                SectionPanel(title: "Loading", subtitle: appState.dietCoachResultStatus) {
                    ProgressView()
                        .tint(BrandColors.violet)
                }
            } else {
                ForEach(insights) { insight in
                    DietCoachInsightCard(insight: insight)
                }
            }
        }
    }
}

private struct DietCoachInsightCard: View {
    var insight: DietCoachInsight

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                BrandIconBadge(
                    systemImage: insight.systemImage,
                    foregroundColor: insight.tone == .attention ? BrandColors.evergreen : .white,
                    backgroundColor: insight.badgeBackgroundColor
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(insight.title)
                        .font(.headline)
                        .foregroundStyle(BrandColors.charcoal)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(insight.summary)
                        .font(.subheadline)
                        .lineSpacing(2)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider()
                .overlay(BrandColors.sage.opacity(0.45))

            Text(insight.action)
                .font(.callout.weight(.semibold))
                .lineSpacing(2)
                .foregroundStyle(BrandColors.evergreen)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panelStyle()
    }
}

private extension DietCoachInsight {
    var badgeBackgroundColor: Color {
        switch tone {
        case .steady:
            BrandColors.evergreen
        case .attention:
            BrandColors.gold.opacity(0.32)
        case .positive:
            BrandColors.violet
        }
    }
}

#Preview("Diet coach long guidance") {
    ScrollView {
        VStack(spacing: 12) {
            DietCoachInsightCard(
                insight: DietCoachInsight(
                    title: "Go lighter on sodium at dinner with a longer title that needs room to wrap",
                    summary: "Sodium is already fairly high at 2615mg, mostly from the adobo and burger meal. That does not mean anything is wrong, just that dinner is a good place to be more moderate.",
                    action: "Choose a less salty dinner if possible: grilled or home-cooked protein, vegetables, and simpler seasoning. Skip extra sauces or salty sides if you can.",
                    systemImage: "drop.fill",
                    tone: .attention
                )
            )

            DietCoachInsightCard(
                insight: DietCoachInsight(
                    title: "A small recovery-friendly snack is fine if hungry",
                    summary: "Your hunger is moderate and energy is okay, with 30 minutes available and no soreness. If dinner is still far away, a simple snack can help avoid getting overly hungry.",
                    action: "If needed, have something small and practical like yogurt, a boiled egg, fruit plus protein, or a whey shake with water or milk.",
                    systemImage: "sparkles",
                    tone: .positive
                )
            )
        }
        .padding(20)
    }
    .background(BrandBackground())
}
