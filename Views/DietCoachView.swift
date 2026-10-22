import SwiftUI

struct DietCoachView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState
    @State private var isRefreshing = false

    private var totals: DietaryTotals {
        appState.todayMealTotals
    }

    private var insights: [DietCoachInsight] {
        appState.dietCoachResult?.insights ?? []
    }

    private var mealSubtitle: String {
        appState.hasSavedMealsToday ? "Totals from meals you saved in Velora today." : "No meals saved in Velora today."
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    todayNutrition
                    healthNutrition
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
                await refreshGuidance()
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
                backgroundColor: BrandColors.buttonFill
            )

            VStack(alignment: .leading, spacing: 8) {
                Text("Food guidance for today")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(BrandColors.evergreen)

                Text("A practical next step, shaped by your meals, daily activity, and how you feel today.")
                    .font(.callout)
                    .lineSpacing(2)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.74))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .panelStyle()
    }

    private var todayNutrition: some View {
        SectionPanel(title: "Your saved meals today", subtitle: mealSubtitle) {
            MetricRow(label: "Calories", value: "\(Int(totals.caloriesKcal)) kcal")
            MetricRow(label: "Protein", value: "\(Int(totals.proteinG)) g")
            MetricRow(label: "Carbs", value: "\(Int(totals.carbsG)) g")
            MetricRow(label: "Fat", value: "\(Int(totals.fatG)) g")
            DisclosureGroup("More nutrients") {
                VStack(spacing: 12) {
                    MetricRow(label: "Fiber", value: "\(Int(totals.fiberG)) g")
                    MetricRow(label: "Sugar", value: "\(Int(totals.sugarG)) g")
                    MetricRow(label: "Sat. fat", value: "\(Int(totals.saturatedFatG)) g")
                    MetricRow(label: "Sodium", value: "\(Int(totals.sodiumMg)) mg")
                }.padding(.top, 12)
            }

            if !appState.hasSavedMealsToday {
                Divider()
                    .overlay(BrandColors.sage.opacity(0.45))

                Text("Save a meal when you are ready. A zero here means no Velora meals have been logged, rather than no food eaten.")
                    .font(.footnote)
                    .lineSpacing(2)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.66))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var healthNutrition: some View {
        DisclosureGroup("Nutrition from Apple Health") {
            SectionPanel(title: "Apple Health", subtitle: "Shown separately from your Velora meal journal. These totals may include meals saved by other apps.") {
                MetricRow(label: "Calories", value: healthValue(.calories, suffix: "kcal"))
                MetricRow(label: "Protein", value: healthValue(.protein, suffix: "g"))
                MetricRow(label: "Carbs", value: healthValue(.carbs, suffix: "g"))
                MetricRow(label: "Fat", value: healthValue(.fat, suffix: "g"))
            }.padding(.top, 12)
        }
        .foregroundStyle(BrandColors.charcoal)
    }

    private func healthValue(_ metric: HealthMetric, suffix: String) -> String {
        guard let value = appState.healthSnapshot.value(for: metric) else { return "No data" }
        return "\(Int(value.rounded()).formatted()) \(suffix)"
    }

    private var currentContext: some View {
        SectionPanel(title: "Current context") {
            MetricRow(label: "Goal", value: appState.profile.targetBodyDirection.rawValue)
            MetricRow(label: "Activity", value: appState.profile.activityLevel.rawValue)
            MetricRow(label: "Steps", value: healthValue(.steps, suffix: "steps"))

            if let checkIn = appState.latestCheckIn, Calendar.current.isDateInToday(checkIn.checkedInAt) {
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
                SectionPanel(title: isRefreshing ? "Preparing guidance" : "Guidance unavailable", subtitle: isRefreshing ? "Bringing your latest information together." : appState.dietCoachResultStatus) {
                    if isRefreshing {
                        ProgressView("Preparing food guidance")
                            .tint(BrandColors.violet)
                    } else {
                        Button("Try again") { Task { await refreshGuidance() } }
                            .buttonStyle(SecondaryCapsuleButtonStyle())
                    }
                }
            } else {
                ForEach(insights) { insight in
                    DietCoachInsightCard(insight: insight)
                }
                if let result = appState.dietCoachResult {
                    Text("\(result.model == "local-rules-v1" ? "On-device guidance" : "AI-assisted guidance") · Updated \(result.createdAt.formatted(date: .omitted, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.75))
                }
            }
        }
    }

    private func refreshGuidance() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        await appState.refreshDietCoachResult()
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
            BrandColors.buttonFill
        case .attention:
            BrandColors.gold.opacity(0.32)
        case .positive:
            BrandColors.accentFill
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
