import SwiftUI

struct DietCoachView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState

    private var totals: DietaryTotals {
        appState.todayMealTotals
    }

    private var insights: [DietCoachInsight] {
        DietCoachInsight.generate(
            profile: appState.profile,
            meals: appState.mealRecords,
            totals: totals,
            latestCheckIn: appState.latestCheckIn,
            healthSnapshot: appState.healthSnapshot
        )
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

                Text("Built from your goal, saved meals, Health data, and saved workout context. AI is off for this pass, so these suggestions do not use tokens.")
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
                MetricRow(label: "Workout context", value: checkIn.summaryText)
                if !checkIn.notes.isEmpty {
                    Text(checkIn.notes)
                        .font(.footnote)
                        .lineSpacing(2)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.66))
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("Workout context lets the coach adjust for energy, soreness, and available time.")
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

            ForEach(insights) { insight in
                DietCoachInsightCard(insight: insight)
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
                    foregroundColor: insight.badgeForegroundColor,
                    backgroundColor: insight.badgeBackgroundColor
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(insight.title)
                        .font(.headline)
                        .foregroundStyle(BrandColors.charcoal)

                    Text(insight.summary)
                        .font(.subheadline)
                        .lineSpacing(2)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Divider()
                .overlay(BrandColors.sage.opacity(0.45))

            Text(insight.action)
                .font(.callout.weight(.semibold))
                .lineSpacing(2)
                .foregroundStyle(BrandColors.evergreen)
                .fixedSize(horizontal: false, vertical: true)
        }
        .panelStyle()
    }
}

private struct DietCoachInsight: Identifiable, Equatable {
    enum Tone: Equatable {
        case steady
        case attention
        case positive
    }

    var id = UUID()
    var title: String
    var summary: String
    var action: String
    var systemImage: String
    var tone: Tone

    var badgeForegroundColor: Color {
        tone == .attention ? BrandColors.evergreen : .white
    }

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

    static func generate(
        profile: UserProfile,
        meals: [MealRecord],
        totals: DietaryTotals,
        latestCheckIn: CheckIn?,
        healthSnapshot: HealthSnapshot
    ) -> [DietCoachInsight] {
        var insights: [DietCoachInsight] = []

        if meals.isEmpty {
            insights.append(
                DietCoachInsight(
                    title: "Start with one real meal",
                    summary: "There are no saved meals for today yet, so the coach is using Health data and your profile as the starting point.",
                    action: "Scan your next meal and add what you know. After saving, this screen can speak to today's actual food.",
                    systemImage: "camera.fill",
                    tone: .attention
                )
            )
        }

        if totals.proteinG > 0 && totals.proteinG < 60 {
            insights.append(
                DietCoachInsight(
                    title: "Add a protein anchor",
                    summary: "Protein is still light today at \(Int(totals.proteinG)) g, which can make hunger harder to manage later.",
                    action: "For the next meal, choose one clear protein source first, then build the plate around it.",
                    systemImage: "bolt.heart.fill",
                    tone: .attention
                )
            )
        } else if totals.proteinG >= 60 {
            insights.append(
                DietCoachInsight(
                    title: "Protein is on track",
                    summary: "You have logged about \(Int(totals.proteinG)) g of protein today, which gives the rest of the day a steady base.",
                    action: "Keep the next choice simple: protein, fiber, and enough carbs if you still have activity ahead.",
                    systemImage: "checkmark.seal.fill",
                    tone: .positive
                )
            )
        }

        if let latestCheckIn {
            if latestCheckIn.energyLevel <= 2 {
                insights.append(
                    DietCoachInsight(
                        title: "Keep food easy on low energy",
                        summary: "Your saved workout context has energy at \(latestCheckIn.energyLevel)/5, so complicated meal choices may feel heavier than usual.",
                        action: "Pick a simple protein-forward meal or snack you already know works.",
                        systemImage: "clock.badge.checkmark",
                        tone: .attention
                    )
                )
            }

            if latestCheckIn.sorenessLevel >= 4 {
                insights.append(
                    DietCoachInsight(
                        title: "Support recovery",
                        summary: "Soreness is high in your workout context, so recovery matters today.",
                        action: "Make the next meal steady: protein, carbs, fluids, and enough total food to recover.",
                        systemImage: "leaf.fill",
                        tone: .steady
                    )
                )
            }
        }

        insights.append(goalInsight(for: profile.targetBodyDirection, totals: totals, healthSnapshot: healthSnapshot))

        if !profile.dietaryRestrictions.isEmpty || !profile.dietaryPreferences.isEmpty {
            let preferences = (profile.dietaryPreferences + profile.dietaryRestrictions).joined(separator: ", ")
            insights.append(
                DietCoachInsight(
                    title: "Respect your food rules",
                    summary: "Your profile includes: \(preferences).",
                    action: "Use those as guardrails for suggestions and meal reviews, especially once AI coaching is enabled.",
                    systemImage: "slider.horizontal.3",
                    tone: .steady
                )
            )
        }

        return Array(insights.prefix(4))
    }

    private static func goalInsight(
        for goal: TargetBodyDirection,
        totals: DietaryTotals,
        healthSnapshot: HealthSnapshot
    ) -> DietCoachInsight {
        switch goal {
        case .leaner:
            return DietCoachInsight(
                title: "Keep the plate calm",
                summary: "Your goal is to get leaner, so today's best move is steady control instead of aggressive restriction.",
                action: "Prioritize protein and vegetables next, then keep starch and fats intentional.",
                systemImage: "scalemass.fill",
                tone: .steady
            )
        case .buildMuscle:
            return DietCoachInsight(
                title: "Fuel muscle gain cleanly",
                summary: "Your goal is to build muscle, and you have \(healthSnapshot.exerciseMinutes) exercise minutes logged today.",
                action: "Pair protein with carbs around training or your next active window.",
                systemImage: "figure.strengthtraining.traditional",
                tone: .steady
            )
        case .maintain:
            return DietCoachInsight(
                title: "Maintain without overcorrecting",
                summary: "Your goal is maintenance, so the coach is looking for rhythm more than strict restriction.",
                action: "Choose a balanced next meal and avoid compensating too hard for earlier choices.",
                systemImage: "equal.circle.fill",
                tone: .steady
            )
        case .performance:
            return DietCoachInsight(
                title: "Support performance",
                summary: "Your goal is fitness performance, and today's steps are at \(healthSnapshot.steps.formatted()).",
                action: "Do not let the next meal get too light if you still want energy for movement later.",
                systemImage: "flame.fill",
                tone: .steady
            )
        }
    }
}
