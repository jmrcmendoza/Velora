import SwiftUI
import UIKit

struct TodayView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isShowingMealJournal = false
    @State private var isShowingProgress = false
    @State private var isShowingMealReview = false
    @State private var isShowingSettings = false
    @State private var isShowingDietCoach = false
    @State private var isShowingWorkoutCoach = false
    @State private var todayBanner: TodayBanner?

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        topActionArea
                        heroCard
                        healthSummary(scrollProxy: proxy)
                        if let todayBanner {
                            InlineStatusBanner(
                                title: todayBanner.title,
                                message: todayBanner.message,
                                systemImage: todayBanner.systemImage
                            )
                            .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                        }
                        mealsToday
                        coachCards
                            .id(ScrollTarget.coachCards)
                        DisclosureGroup("More about today") { dailyRecap.padding(.top, 12) }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(BrandColors.charcoal)
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
                .refreshable {
                    await refreshDashboard()
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    HStack(alignment: .top, spacing: 8) {
                        dockAction("Food coach", systemImage: "leaf") { isShowingDietCoach = true }
                        dockAction("Scan meal", systemImage: "camera.fill", prominent: true) { isShowingMealReview = true }
                        dockAction("Workout", systemImage: "figure.strengthtraining.traditional") { isShowingWorkoutCoach = true }
                    }
                    // Keep persistent navigation usable like a system tab bar; content retains full text scaling.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial)
                }
                .background(BrandBackground())
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .task {
                await refreshDashboard()
            }
            .sheet(isPresented: $isShowingMealReview) {
                MealCaptureFlowView { reviewedMeal in
                    showMealSavedBanner(for: reviewedMeal)
                }
                    .environmentObject(appState)
            }
            .sheet(isPresented: $isShowingDietCoach) {
                DietCoachView()
                    .environmentObject(appState)
            }
            .sheet(isPresented: $isShowingWorkoutCoach) {
                WorkoutCoachView()
                    .environmentObject(appState)
            }
            .sheet(isPresented: $isShowingMealJournal) {
                MealJournalView().environmentObject(appState)
            }
            .sheet(isPresented: $isShowingProgress) {
                WellnessProgressView().environmentObject(appState)
            }
            .sheet(isPresented: $isShowingSettings) {
                SettingsView()
                    .environmentObject(appState)
            }
        }
    }

    private var topActionArea: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Today")
                    .font(.largeTitle.bold())
                    .foregroundStyle(BrandColors.evergreen)
                    .accessibilityAddTraits(.isHeader)
                Text(Date.now, format: .dateTime.weekday(.wide).month(.abbreviated).day())
                    .font(.subheadline)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.75))
            }
            Spacer(minLength: 0)
            Button { isShowingProgress = true } label: {
                Image(systemName: "chart.bar.xaxis")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Weekly progress")
            Button { isShowingSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Settings")
        }
        .foregroundStyle(BrandColors.evergreen)
        .buttonStyle(.plain)
    }

    private func dockAction(_ title: String, systemImage: String, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.title3.weight(.semibold))
                    .frame(height: 26)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.vertical, 6)
            .foregroundStyle(prominent ? Color.white : BrandColors.evergreen)
            .background(prominent ? BrandColors.buttonFill : .clear)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private var heroCard: some View {
        let content = TodayHeroContent.make(
            firstName: appState.profile.firstName,
            healthState: appState.healthDataState,
            healthSnapshot: appState.healthSnapshot,
            mealRecords: appState.mealRecords,
            latestCheckIn: appState.latestCheckIn
        )
        return VStack(alignment: .leading, spacing: 10) {
            Text(content.greetingText)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(BrandColors.violet)
            Text(content.title.replacingOccurrences(of: "\n", with: " "))
                .font(.title2.bold())
                .foregroundStyle(BrandColors.evergreen)
                .accessibilityAddTraits(.isHeader)
            Text(content.subtitle)
                .font(.body)
                .foregroundStyle(BrandColors.charcoal.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
            Label(content.statusText, systemImage: content.systemImage)
                .font(.caption.weight(.medium))
                .foregroundStyle(BrandColors.charcoal.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panelStyle()
    }

    private var dailyRecap: some View {
        let items = TodayRecapItem.make(
            healthState: appState.healthDataState,
            healthSnapshot: appState.healthSnapshot,
            mealRecords: appState.mealRecords,
            latestCheckIn: appState.latestCheckIn,
            workoutResult: appState.workoutCoachResult,
            coachStatus: appState.coachSyncStatus
        )

        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("What changed?")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(BrandColors.charcoal)

                Spacer()

                Text(appState.coachSyncStatus)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(BrandColors.violet)
                    .lineLimit(1)
                    .minimumScaleFactor(0.74)
            }

            ForEach(items) { item in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: item.systemImage)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(item.tint)
                        .frame(width: 24, height: 24)
                        .background(item.tint.opacity(0.12))
                        .clipShape(Circle())

                    Text(item.text)
                        .font(.subheadline)
                        .lineSpacing(2)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.74))
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 0)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(BrandColors.sage.opacity(0.42), lineWidth: 1)
        )
        .shadow(color: BrandColors.evergreen.opacity(0.06), radius: 16, y: 8)
    }

    private func healthSummary(scrollProxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                sectionTitle("Your day so far")
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Spacer()
                Button {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86)) {
                        scrollProxy.scrollTo(ScrollTarget.coachCards, anchor: .top)
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text("See insights")
                        Image(systemName: "chevron.right")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(BrandColors.evergreen)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 10)
                    .background(BrandColors.sage.opacity(0.28))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            LazyVGrid(columns: dynamicTypeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                WellnessMetricCard(metric: .steps(appState.healthSnapshot, appState.healthTrends))
                WellnessMetricCard(metric: .activeEnergy(appState.healthSnapshot, appState.healthTrends))
                WellnessMetricCard(metric: .exercise(appState.healthSnapshot, appState.healthTrends))
                WellnessMetricCard(metric: .sleep(appState.healthSnapshot, appState.healthTrends))
            }
        }
    }

    private var mealsToday: some View {
        let mealTotals = appState.todayMealTotals
        let mealCount = appState.mealRecords.count
        let calories = Int(mealTotals.caloriesKcal)
        let protein = Int(mealTotals.proteinG)
        let latestPhotoPath = appState.mealRecords.sorted { $0.capturedAt > $1.capturedAt }.first?.displayPhotoPath

        return Button {
            isShowingMealJournal = true
        } label: {
            HStack(spacing: 12) {
                BrandIconBadge(systemImage: "takeoutbag.and.cup.and.straw", foregroundColor: BrandColors.evergreen)
                    .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 5) {
                    Text("Meals today")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(BrandColors.evergreen)
                    Text(appState.hasSavedMealsToday ? "\(mealCount) meals logged · View journal" : "Open your meal journal")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(BrandColors.charcoal.opacity(0.68))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                    if appState.hasSavedMealsToday {
                        Text("\(calories) kcal • \(protein)g protein")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(BrandColors.charcoal.opacity(0.68))
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                LatestMealImage(photoPath: latestPhotoPath, hasLoggedMeal: appState.hasSavedMealsToday)
                    .frame(width: 64, height: 64)
                Image(systemName: "chevron.right")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(BrandColors.charcoal.opacity(0.48))
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 112)
            .background(BrandColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: BrandColors.evergreen.opacity(0.08), radius: 22, y: 12)
        }
        .buttonStyle(.plain)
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

            if appState.coachCards.isEmpty {
                SectionPanel(title: "Start with one small step") {
                    Text("Save a meal or check your workout readiness. Your daily guidance will appear here as more information becomes available.")
                        .font(.body)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.82))
                }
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
                    if !card.whyThisToday.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        DisclosureGroup("Why this suggestion") {
                            Text(card.whyThisToday)
                                .font(.subheadline)
                                .foregroundStyle(BrandColors.charcoal.opacity(0.82))
                                .padding(.top, 8)
                        }
                        .font(.subheadline)
                    }

                    Button {
                        performCoachCardAction(for: card.type)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: card.type.actionSystemImage)
                            Text(card.type.actionTitle)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                        }
                    }
                    .buttonStyle(CoachCardActionButtonStyle())
                }
                .panelStyle()
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.title2.bold())
            .foregroundStyle(BrandColors.evergreen)
    }

    private func refreshDashboard() async {
        await appState.refreshHealthSnapshot()
        await appState.refreshSettings()
        await appState.refreshMeals()
        await appState.refreshLatestCheckIn()
        await appState.refreshDailyCoach()
    }

    private func showMealSavedBanner(for meal: MealEstimateResult) {
        let calories = Int(meal.caloriesKcal.rounded())
        let protein = Int(meal.proteinG.rounded())
        let name = meal.mealName.trimmingCharacters(in: .whitespacesAndNewlines)
        let mealName = name.isEmpty ? "Meal" : name
        let banner = TodayBanner(
            title: "Meal saved",
            message: "\(mealName) added: \(calories) kcal and \(protein)g protein."
        )

        withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.88)) {
            todayBanner = banner
        }

        Task {
            try? await Task.sleep(for: .seconds(4))
            guard todayBanner?.id == banner.id else {
                return
            }

            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) {
                todayBanner = nil
            }
        }
    }

    private func performCoachCardAction(for type: CoachCardType) {
        switch type {
        case .food: isShowingDietCoach = true
        case .workout: isShowingWorkoutCoach = true
        case .lifestyle: isShowingProgress = true
        }
    }

}

private enum ScrollTarget {
    static let coachCards = "coachCards"
}

private struct TodayBanner: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var message: String
    var systemImage: String = "checkmark.circle.fill"
}

private struct TodayHeroContent {
    var badgeText: String
    var greetingText: String
    var title: String
    var subtitle: String
    var statusText: String
    var systemImage: String
    var statusTint: Color
    var statusBackground: Color

    static func make(
        firstName: String?,
        healthState: HealthDataState,
        healthSnapshot: HealthSnapshot,
        mealRecords: [MealRecord],
        latestCheckIn: CheckIn?
    ) -> TodayHeroContent {
        let greetingText = greeting(firstName: firstName)
        let latestCheckIn = latestCheckIn.flatMap { Calendar.current.isDateInToday($0.checkedInAt) ? $0 : nil }

        if case .refreshing = healthState {
            return TodayHeroContent(
                badgeText: "Syncing",
                greetingText: greetingText,
                title: "Refreshing\nyour day.",
                subtitle: "Updating your activity, sleep, and meal information.",
                statusText: healthState.heroStatusText,
                systemImage: healthState.systemImage,
                statusTint: healthState.heroTint,
                statusBackground: healthState.heroBackground
            )
        }

        if let latestCheckIn, latestCheckIn.sorenessLevel >= 4 {
            return TodayHeroContent(
                badgeText: "Recovery",
                greetingText: greetingText,
                title: "Protect recovery\ntoday.",
                subtitle: "Soreness is high, so keep movement clean and let meals support repair.",
                statusText: latestCheckIn.summaryText,
                systemImage: "figure.cooldown",
                statusTint: BrandColors.gold,
                statusBackground: BrandColors.gold.opacity(0.18)
            )
        }

        if let latestCheckIn, latestCheckIn.energyLevel <= 2 {
            return TodayHeroContent(
                badgeText: "Readiness",
                greetingText: greetingText,
                title: "Keep the effort\nmeasured.",
                subtitle: "Energy is running low, so today’s useful move is steady food and a realistic workout window.",
                statusText: latestCheckIn.summaryText,
                systemImage: "battery.25",
                statusTint: BrandColors.gold,
                statusBackground: BrandColors.gold.opacity(0.18)
            )
        }

        if let sleepHours = healthSnapshot.value(for: .sleep), sleepHours < 6.5 {
            return TodayHeroContent(
                badgeText: "Sleep",
                greetingText: greetingText,
                title: "Go easier,\nrecover better.",
                subtitle: "Sleep looks light, so Velora will favor simple meals and lower-pressure movement.",
                statusText: "\(sleepHours.formatted(.number.precision(.fractionLength(1)))) hr sleep synced",
                systemImage: "moon.zzz.fill",
                statusTint: BrandColors.violet,
                statusBackground: BrandColors.sage.opacity(0.36)
            )
        }

        if healthSnapshot.exerciseMinutes >= 30 || healthSnapshot.steps >= 8_000 {
            return TodayHeroContent(
                badgeText: "Momentum",
                greetingText: greetingText,
                title: "You’ve got\nmomentum.",
                subtitle: "Activity is already moving, so the rest of today can focus on staying fueled and steady.",
                statusText: "\(healthSnapshot.steps.formatted()) steps, \(healthSnapshot.exerciseMinutes) min exercise",
                systemImage: "flame.fill",
                statusTint: BrandColors.evergreen,
                statusBackground: BrandColors.sage.opacity(0.34)
            )
        }

        if !mealRecords.isEmpty {
            let totals = mealRecords.dietaryTotals
            return TodayHeroContent(
                badgeText: "Meals",
                greetingText: greetingText,
                title: "Food context\nis clearer.",
                subtitle: "Your saved meals help shape a useful next step for today.",
                statusText: "\(mealRecords.count) saved meals, \(Int(totals.proteinG))g protein",
                systemImage: "fork.knife",
                statusTint: BrandColors.evergreen,
                statusBackground: BrandColors.sage.opacity(0.34)
            )
        }

        return TodayHeroContent(
            badgeText: "Today",
            greetingText: greetingText,
            title: "Your wellness,\nclearer today.",
            subtitle: healthState.canGenerateCoach
                ? "Start with one real signal: a meal, a readiness check, or a short movement block."
                : "Connect Apple Health or log one meal so today’s guidance can get more personal.",
            statusText: healthState.heroStatusText,
            systemImage: healthState.systemImage,
            statusTint: healthState.heroTint,
            statusBackground: healthState.heroBackground
        )
    }

    private static func greeting(firstName: String?, date: Date = .now, calendar: Calendar = .current) -> String {
        let hour = calendar.component(.hour, from: date)
        let baseGreeting: String

        switch hour {
        case 5..<12:
            baseGreeting = "Good morning"
        case 12..<18:
            baseGreeting = "Good afternoon"
        default:
            baseGreeting = "Good evening"
        }

        guard let firstName, !firstName.isEmpty else {
            return baseGreeting
        }

        return "\(baseGreeting), \(firstName)"
    }
}

private struct TodayRecapItem: Identifiable {
    let id = UUID()
    var text: String
    var systemImage: String
    var tint: Color

    static func make(
        healthState: HealthDataState,
        healthSnapshot: HealthSnapshot,
        mealRecords: [MealRecord],
        latestCheckIn: CheckIn?,
        workoutResult: WorkoutCoachResult?,
        coachStatus: String
    ) -> [TodayRecapItem] {
        var items: [TodayRecapItem] = []

        if !mealRecords.isEmpty {
            let totals = mealRecords.dietaryTotals
            items.append(
                TodayRecapItem(
                    text: "\(mealRecords.count) saved meals give Velora \(Int(totals.caloriesKcal)) kcal and \(Int(totals.proteinG))g protein to work from.",
                    systemImage: "fork.knife",
                    tint: BrandColors.evergreen
                )
            )
        }

        if let latestCheckIn, Calendar.current.isDate(latestCheckIn.checkedInAt, inSameDayAs: .now) {
            items.append(
                TodayRecapItem(
                    text: "Readiness is set: energy \(latestCheckIn.energyLevel)/5, soreness \(latestCheckIn.sorenessLevel)/5, \(latestCheckIn.availableMinutes) minutes available.",
                    systemImage: "slider.horizontal.3",
                    tint: latestCheckIn.sorenessLevel >= 4 || latestCheckIn.energyLevel <= 2 ? BrandColors.gold : BrandColors.violet
                )
            )
        }

        if let workoutResult, Calendar.current.isDateInToday(workoutResult.resultDate) {
            items.append(
                TodayRecapItem(
                    text: "Workout guidance is ready: \(workoutResult.plan.title) for about \(workoutResult.plan.estimatedDurationMinutes) minutes.",
                    systemImage: "figure.strengthtraining.traditional",
                    tint: BrandColors.violet
                )
            )
        }

        if items.count < 3 {
            switch healthState {
            case .appleHealth:
                let values = [
                    healthSnapshot.value(for: .steps).map { "\(Int($0).formatted()) steps" },
                    healthSnapshot.value(for: .exercise).map { "\(Int($0).formatted()) exercise minutes" }
                ].compactMap { $0 }
                items.append(
                    TodayRecapItem(
                        text: values.isEmpty ? "Apple Health is connected. No activity samples are available today." : "Apple Health has recorded \(values.joined(separator: " and ")) today.",
                        systemImage: "heart.text.square.fill",
                        tint: BrandColors.evergreen
                    )
                )
            case .refreshing:
                items.append(
                    TodayRecapItem(
                        text: "Health data is refreshing, so coach cards may update once the sync finishes.",
                        systemImage: "arrow.clockwise",
                        tint: BrandColors.violet
                    )
                )
            case .sample, .unavailable:
                items.append(
                    TodayRecapItem(
                        text: "Health data is limited, so today’s guidance is using saved meals, readiness, and profile defaults.",
                        systemImage: "heart.slash",
                        tint: BrandColors.gold
                    )
                )
            }
        }

        if items.count < 3 {
            items.append(
                TodayRecapItem(
                    text: coachStatus,
                    systemImage: "sparkles",
                    tint: BrandColors.violet
                )
            )
        }

        return Array(items.prefix(3))
    }
}

private struct CoachCardActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.semibold))
            .foregroundStyle(BrandColors.evergreen)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(configuration.isPressed ? BrandColors.sage.opacity(0.62) : BrandColors.sage.opacity(0.34))
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct WellnessMetricCard: View {
    var metric: WellnessMetric

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(metric.title, systemImage: metric.systemImage)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(BrandColors.charcoal.opacity(0.82))
            Text(metric.valueText)
                .font(.title2.bold())
                .foregroundStyle(BrandColors.evergreen)
                .fixedSize(horizontal: false, vertical: true)
            Text(metric.comparisonText)
                .font(.caption)
                .foregroundStyle(BrandColors.charcoal.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
            if metric.trendValues.count > 1 {
                MiniLineChart(values: metric.trendValues)
                    .frame(height: 24)
                    .accessibilityHidden(true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .leading)
        .background(BrandColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private enum WellnessMetric {
    case steps(HealthSnapshot, HealthTrendSummary)
    case activeEnergy(HealthSnapshot, HealthTrendSummary)
    case exercise(HealthSnapshot, HealthTrendSummary)
    case sleep(HealthSnapshot, HealthTrendSummary)

    var healthMetric: HealthMetric {
        switch self {
        case .steps: .steps
        case .activeEnergy: .activeEnergy
        case .exercise: .exercise
        case .sleep: .sleep
        }
    }
    var snapshot: HealthSnapshot {
        switch self {
        case .steps(let snapshot, _), .activeEnergy(let snapshot, _), .exercise(let snapshot, _), .sleep(let snapshot, _): snapshot
        }
    }
    var points: [HealthMetricTrendPoint] {
        switch self {
        case .steps(_, let trends): trends.steps
        case .activeEnergy(_, let trends): trends.activeEnergy
        case .exercise(_, let trends): trends.exercise
        case .sleep(_, let trends): trends.sleep
        }
    }
    var title: String {
        switch self {
        case .steps: "Steps"
        case .activeEnergy: "Active energy"
        case .exercise: "Exercise"
        case .sleep: "Sleep"
        }
    }
    var valueText: String {
        guard let value = snapshot.value(for: healthMetric) else { return "No data" }
        return formatted(value)
    }
    private func formatted(_ value: Double) -> String {
        switch self {
        case .steps: return Int(value.rounded()).formatted()
        case .activeEnergy: return "\(Int(value.rounded()).formatted()) kcal"
        case .exercise: return "\(Int(value.rounded()).formatted()) min"
        case .sleep: return "\(value.formatted(.number.precision(.fractionLength(1)))) hr"
        }
    }
    var systemImage: String {
        switch self {
        case .steps: "figure.walk"
        case .activeEnergy: "flame"
        case .exercise: "timer"
        case .sleep: "moon"
        }
    }
    var comparisonText: String {
        guard let current = snapshot.value(for: healthMetric) else { return "No Health samples available" }
        guard let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: snapshot.date),
              let previous = points.last(where: { Calendar.current.isDate($0.date, inSameDayAs: yesterday) })?.value else {
            return "No yesterday comparison yet"
        }
        guard previous > 0 else { return "Yesterday: \(formatted(previous))" }
        let change = WeeklyWellnessSummary.percentageChange(current: current, previous: previous) ?? 0
        let sign = change > 0 ? "+" : ""
        return "\(sign)\(Int(change.rounded()))% vs yesterday’s total"
    }
    var trendValues: [Double] {
        let calendar = Calendar.current
        let earliest = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: snapshot.date)) ?? snapshot.date
        return points.filter { $0.date >= earliest && $0.date <= snapshot.date }.sorted { $0.date < $1.date }.map(\.value)
    }
}

private struct MiniLineChart: View {
    var values: [Double]

    var body: some View {
        TrendLineShape(values: values)
            .stroke(
                LinearGradient(
                    colors: [BrandColors.sage, BrandColors.violet],
                    startPoint: .leading,
                    endPoint: .trailing
                ),
                style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
            )
    }
}

private struct MiniBarChart: View {
    var values: [Double]

    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(Array(normalizedValues.enumerated()), id: \.offset) { _, value in
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [BrandColors.sage.opacity(0.75), BrandColors.violet.opacity(0.82)],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .frame(width: 4, height: max(7, 30 * value))
            }
        }
    }

    private var normalizedValues: [Double] {
        let maxValue = values.max() ?? 1
        let minValue = values.min() ?? 0
        let range = max(maxValue - minValue, 1)

        return values.suffix(8).map { 0.25 + (($0 - minValue) / range) * 0.75 }
    }
}

private struct TrendLineShape: Shape {
    var values: [Double]

    func path(in rect: CGRect) -> Path {
        guard values.count > 1 else { return Path() }
        let maxValue = values.max() ?? 1
        let minValue = values.min() ?? 0
        let range = max(maxValue - minValue, 1)
        var path = Path()

        for (index, value) in values.enumerated() {
            let progress = CGFloat(index) / CGFloat(values.count - 1)
            let normalized = CGFloat((value - minValue) / range)
            let point = CGPoint(
                x: rect.minX + rect.width * progress,
                y: rect.maxY - rect.height * normalized
            )

            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }

        return path
    }
}

private struct MealPlateIllustration: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(.white)
                .shadow(color: BrandColors.evergreen.opacity(0.12), radius: 10, y: 6)
            Circle()
                .stroke(BrandColors.sage.opacity(0.55), lineWidth: 1)

            Group {
                Circle()
                    .fill(Color(red: 0.42, green: 0.64, blue: 0.27))
                    .frame(width: 24, height: 24)
                    .offset(x: -18, y: -8)
                Circle()
                    .fill(Color(red: 0.89, green: 0.40, blue: 0.16))
                    .frame(width: 18, height: 18)
                    .offset(x: 10, y: -17)
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(red: 0.91, green: 0.68, blue: 0.43))
                    .frame(width: 38, height: 18)
                    .rotationEffect(.degrees(18))
                    .offset(x: 8, y: 8)
                Circle()
                    .fill(Color(red: 0.69, green: 0.83, blue: 0.39))
                    .frame(width: 16, height: 16)
                    .offset(x: -3, y: -2)
                Circle()
                    .fill(Color(red: 0.94, green: 0.76, blue: 0.20))
                    .frame(width: 12, height: 12)
                    .offset(x: -24, y: 13)
            }
            .clipShape(Circle().inset(by: 10))
        }
    }
}

private struct LatestMealImage: View {
    var photoPath: String?
    var hasLoggedMeal: Bool = true

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if hasLoggedMeal {
                MealPlateIllustration()
            } else {
                Image(systemName: "fork.knife")
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(BrandColors.evergreen)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(BrandColors.sage.opacity(0.50))
            }
        }
        .clipShape(Circle())
        .overlay(Circle().stroke(.white, lineWidth: 2))
        .shadow(color: BrandColors.evergreen.opacity(0.10), radius: 10, y: 6)
    }

    private var image: UIImage? {
        guard let photoPath else {
            return nil
        }

        return UIImage(contentsOfFile: photoPath)
    }
}

private struct HeroCurveDecoration: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX + 80, y: rect.minY + 8))
        path.addCurve(
            to: CGPoint(x: rect.minX + 20, y: rect.maxY + 24),
            control1: CGPoint(x: rect.maxX - 20, y: rect.midY + 48),
            control2: CGPoint(x: rect.midX + 60, y: rect.maxY + 18)
        )
        return path
    }
}

private extension CoachCardType {
    var systemImage: String {
        switch self { case .food: "fork.knife"; case .workout: "figure.strengthtraining.traditional"; case .lifestyle: "leaf" }
    }
    var actionTitle: String {
        switch self { case .food: "Open food coach"; case .workout: "Open workout"; case .lifestyle: "View weekly progress" }
    }
    var actionSystemImage: String {
        switch self { case .food: "leaf"; case .workout: "figure.strengthtraining.traditional"; case .lifestyle: "chart.bar.xaxis" }
    }
}

private extension HealthDataState {
    var heroStatusText: String {
        switch self {
        case .sample:
            "Apple Health unavailable"
        case .refreshing:
            "Syncing Apple Health"
        case .appleHealth:
            "Apple Health connected"
        case .unavailable:
            "Apple Health unavailable"
        }
    }

    var systemImage: String {
        switch self {
        case .sample, .unavailable:
            "info.circle"
        case .refreshing:
            "arrow.triangle.2.circlepath"
        case .appleHealth:
            "checkmark.circle"
        }
    }

    var heroTint: Color {
        switch self {
        case .sample, .unavailable:
            BrandColors.orange
        case .refreshing, .appleHealth:
            BrandColors.violet
        }
    }

    var heroBackground: Color {
        switch self {
        case .sample, .unavailable:
            BrandColors.peach.opacity(0.62)
        case .refreshing, .appleHealth:
            BrandColors.sage.opacity(0.36)
        }
    }

    var shouldShowHeroStatus: Bool {
        if case .appleHealth = self {
            return false
        }

        return true
    }

    var settingsStatusText: String {
        switch self {
        case .sample:
            "Apple Health not connected"
        case .refreshing:
            "Syncing Apple Health"
        case .appleHealth:
            "Apple Health connected"
        case .unavailable:
            "Apple Health unavailable"
        }
    }

    var settingsDetailText: String {
        switch self {
        case .sample:
            "Connect Apple Health to use your real steps, active energy, exercise, sleep, workouts, and nutrition data."
        case .refreshing:
            "Velora is checking your latest Health data."
        case .appleHealth:
            "Available Health data is shown in your dashboard. Choose whether to save each meal’s reviewed nutrition to Apple Health."
        case .unavailable(let message):
            message
        }
    }

    var canRequestConnection: Bool {
        switch self {
        case .sample, .unavailable:
            true
        case .refreshing, .appleHealth:
            false
        }
    }
}

private extension HealthNutritionWriteAuthorizationStatus {
    var settingsStatusText: String {
        switch self {
        case .authorized:
            "Nutrition write access on"
        case .partial:
            "Nutrition write access partial"
        case .deniedOrMissing:
            "Nutrition write access needed"
        case .unavailable:
            "Nutrition write access unavailable"
        }
    }

    var settingsDetailText: String {
        switch self {
        case .authorized:
            return "Velora can save reviewed meal nutrition to Apple Health. In Health, saved entries may appear under Data from Velora."
        case .partial(_, let missing):
            return "Velora can save some nutrition fields, but still needs access for \(missing.summaryText). Tap Request write access to review the Health access sheet."
        case .deniedOrMissing(let missing):
            if missing.isEmpty {
                return "Tap Request write access to let Velora save reviewed meal nutrition through the Health access sheet."
            }
            return "Tap Request write access to let Velora save reviewed meal nutrition. Needed fields include \(missing.summaryText)."
        case .unavailable(let message):
            return message
        }
    }

    var systemImage: String {
        switch self {
        case .authorized:
            "checkmark.seal"
        case .partial:
            "exclamationmark.circle"
        case .deniedOrMissing:
            "square.and.pencil"
        case .unavailable:
            "heart.slash"
        }
    }

    var tint: Color {
        switch self {
        case .authorized:
            BrandColors.violet
        case .partial, .deniedOrMissing:
            BrandColors.gold
        case .unavailable:
            BrandColors.orange
        }
    }
}

private extension Array where Element == String {
    var summaryText: String {
        let visibleItems = prefix(3).joined(separator: ", ")
        if count > 3 {
            return "\(visibleItems), and \(count - 3) more"
        }
        return visibleItems
    }
}

#Preview {
    TodayView()
        .environmentObject(AppState())
}

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var originalSettings: UserSettings?
    @State private var originalProfile: UserProfile?
    @State private var isShowingDiscardConfirmation = false
    @State private var isShowingSignOutConfirmation = false
    @State private var settings: UserSettings?
    @State private var profile: UserProfile?
    @State private var isSaving = false
    @State private var isUpdatingPassword = false
    @State private var statusMessage: String?
    @State private var statusIsError = false
    @State private var heightInput = ""
    @State private var weightInput = ""
    @State private var originalHeightInput = ""
    @State private var originalWeightInput = ""
    @State private var heightWasEdited = false
    @State private var weightWasEdited = false
    @State private var newPassword = ""
    @State private var confirmNewPassword = ""
    @State private var passwordStatusMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    if let binding = settingsBinding {
                        passwordSection
                        appleHealthStatus
                        preferences(settings: binding)
                        if let profileBinding {
                            personalPreferences(profile: profileBinding, units: binding.wrappedValue.unitSystem)
                            foodAndCoachingPreferences(profile: profileBinding)
                            workoutPreferences(profile: profileBinding)
                        }
                        account
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 120)
                            .panelStyle()
                    }

                    if let statusMessage {
                        Text(statusMessage)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(statusIsError ? BrandColors.error : BrandColors.violet)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .disabled(isSaving || isUpdatingPassword)
                .padding(.horizontal, 18)
                .padding(.vertical, 22)
            }
            .background(BrandBackground())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") {
                        if hasUnsavedChanges { isShowingDiscardConfirmation = true } else { dismiss() }
                    }
                    .disabled(isSaving || isUpdatingPassword)
                    .foregroundStyle(BrandColors.evergreen)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        Task { await saveSettings() }
                    }
                    .foregroundStyle(BrandColors.violet)
                    .disabled(isSaving || isUpdatingPassword || settings == nil || !measurementInputsAreValid)
                }
            }
            .task {
                await appState.refreshSettings()
                await appState.refreshNutritionWriteAuthorizationStatus()
                settings = appState.userSettings
                profile = appState.profile
                originalSettings = settings
                originalProfile = profile
                loadMeasurementInputs()
            }
            .onChange(of: settings?.unitSystem) { oldUnits, newUnits in
                guard let oldUnits, let newUnits, oldUnits != newUnits else { return }
                convertMeasurementInputs(to: newUnits)
            }
            .interactiveDismissDisabled(hasUnsavedChanges || isSaving || isUpdatingPassword)
            .confirmationDialog("Discard your unsaved changes?", isPresented: $isShowingDiscardConfirmation, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            } message: {
                Text("Use Save to keep preference changes before leaving.")
            }
            .confirmationDialog("Sign out and discard your unsaved changes?", isPresented: $isShowingSignOutConfirmation, titleVisibility: .visible) {
                Button("Discard changes and sign out", role: .destructive) {
                    Task { await signOut() }
                }
                Button("Keep editing", role: .cancel) {}
            }
        }
    }

    private var hasUnsavedChanges: Bool {
        settings != originalSettings || profile != originalProfile
            || heightInput != originalHeightInput || weightInput != originalWeightInput
            || !newPassword.isEmpty || !confirmNewPassword.isEmpty
    }

    private var settingsBinding: Binding<UserSettings>? {
        guard settings != nil else {
            return nil
        }

        return Binding(
            get: { settings ?? UserSettings.defaults(for: appState.authenticatedUser?.id ?? UUID()) },
            set: { settings = $0 }
        )
    }

    private var profileBinding: Binding<UserProfile>? {
        guard profile != nil else {
            return nil
        }

        return Binding(
            get: { profile ?? appState.profile },
            set: { profile = $0 }
        )
    }

    private var header: some View {
        HStack(spacing: 14) {
            VeloraMark(size: 52)
            VStack(alignment: .leading, spacing: 4) {
                Text("Velora preferences")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(BrandColors.evergreen)
                Text(appState.settingsSyncStatus)
                    .font(.subheadline)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.62))
            }
            Spacer()
        }
        .panelStyle()
    }

    private var appleHealthStatus: some View {
        SectionPanel(title: "Apple Health") {
            VStack(alignment: .leading, spacing: 12) {
                Label(appState.healthDataState.settingsStatusText, systemImage: appState.healthDataState.systemImage)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(appState.healthDataState.heroTint)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(appState.healthDataState.settingsDetailText)
                    .font(.footnote)
                    .lineSpacing(2)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.62))
                    .fixedSize(horizontal: false, vertical: true)

                Divider()
                    .overlay(BrandColors.sage.opacity(0.45))

                VStack(alignment: .leading, spacing: 8) {
                    Label(appState.healthNutritionWriteStatus.settingsStatusText, systemImage: appState.healthNutritionWriteStatus.systemImage)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(appState.healthNutritionWriteStatus.tint)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Text(appState.healthNutritionWriteStatus.settingsDetailText)
                        .font(.footnote)
                        .lineSpacing(2)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.62))
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        Task { await appState.requestNutritionWriteAuthorization() }
                    } label: {
                        Label("Request write access", systemImage: "square.and.pencil")
                            .font(.callout.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryCapsuleButtonStyle())
                }

                if appState.healthDataState.canRequestConnection {
                    Button {
                        Task { await appState.refreshHealthSnapshot() }
                    } label: {
                        Label("Connect Apple Health", systemImage: "heart.text.square")
                            .font(.callout.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryCapsuleButtonStyle())
                }
            }
        }
    }

    private var passwordSection: some View {
        SectionPanel(title: "Password", subtitle: "Reset the signed-in account password.") {
            VStack(alignment: .leading, spacing: 14) {
                SecureField("New password", text: $newPassword)
                    .textContentType(.newPassword)
                    .fieldStyle()

                SecureField("Confirm new password", text: $confirmNewPassword)
                    .textContentType(.newPassword)
                    .fieldStyle()

                if let passwordStatusMessage {
                    Text(passwordStatusMessage)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(BrandColors.violet)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button {
                    Task { await updatePassword() }
                } label: {
                    if isUpdatingPassword {
                        ProgressView()
                            .tint(BrandColors.violet)
                            .frame(maxWidth: .infinity)
                    } else {
                        Label("Reset password", systemImage: "key.fill")
                            .font(.callout.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(SecondaryCapsuleButtonStyle())
                .disabled(!canUpdatePassword)
            }
        }
    }

    private func preferences(settings: Binding<UserSettings>) -> some View {
        SectionPanel(title: "Preferences", subtitle: "Manage your goal, units, and meal sync.") {
            VStack(spacing: 16) {
                Picker("Goal", selection: settings.goal) {
                    ForEach(TargetBodyDirection.allCases) { goal in
                        Text(goal.rawValue).tag(goal)
                    }
                }

                Picker("Units", selection: settings.unitSystem) {
                    ForEach(UnitSystem.allCases) { unit in
                        Text(unit.title).tag(unit)
                    }
                }

                Toggle("Sync meals and photos", isOn: settings.syncEnabled)
                    .toggleStyle(SwitchToggleStyle(tint: BrandColors.violet))
                Text("When off, meals stay on this device. Your profile and coaching settings still sync.")
                    .font(.footnote)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.8))
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(BrandColors.charcoal)
        }
    }

    private func personalPreferences(profile: Binding<UserProfile>, units: UnitSystem) -> some View {
        SectionPanel(title: "Personal profile", subtitle: "Body details are optional. Leave them blank if you prefer.") {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Name")
                    TextField("Your name", text: profile.displayName)
                        .textContentType(.name)
                        .fieldStyle()
                        .accessibilityLabel("Name")
                }

                Picker("Age range", selection: profile.ageRange) {
                    Text("Not provided").tag(Optional<AgeRange>.none)
                    ForEach(AgeRange.allCases) { age in
                        Text(age.rawValue).tag(Optional(age))
                    }
                }

                Picker("Biological sex", selection: profile.sex) {
                    Text("Not provided").tag(Optional<BiologicalSex>.none)
                    ForEach(BiologicalSex.allCases) { sex in
                        Text(sex.rawValue).tag(Optional(sex))
                    }
                }

                measurementField(
                    title: units == .imperial ? "Height in inches" : "Height in centimeters",
                    text: Binding(get: { heightInput }, set: { heightInput = $0; heightWasEdited = true }),
                    isValid: isOptionalMeasurementValid(heightInput)
                )
                measurementField(
                    title: units == .imperial ? "Current weight in pounds" : "Current weight in kilograms",
                    text: Binding(get: { weightInput }, set: { weightInput = $0; weightWasEdited = true }),
                    isValid: isOptionalMeasurementValid(weightInput)
                )

                Picker("Activity level", selection: profile.activityLevel) {
                    ForEach(ActivityLevel.allCases) { level in
                        Text(level.rawValue).tag(level)
                    }
                }
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(BrandColors.charcoal)
        }
    }

    private func foodAndCoachingPreferences(profile: Binding<UserProfile>) -> some View {
        SectionPanel(title: "Food and coaching", subtitle: "Update preferences and notes whenever your routine changes.") {
            VStack(alignment: .leading, spacing: 16) {
                settingsTextList(title: "Food preferences", values: profile.dietaryPreferences, placeholder: "High protein, plant-forward")
                settingsTextList(title: "Food restrictions or allergies", values: profile.dietaryRestrictions, placeholder: "Dairy-free, no pork")

                VStack(alignment: .leading, spacing: 8) {
                    Text("Typical meal schedule")
                    TextField("For example, 3 meals a day", text: profile.typicalMealSchedule)
                        .fieldStyle()
                        .accessibilityLabel("Typical meal schedule")
                }

                Picker("Coaching tone", selection: profile.coachingTone) {
                    ForEach(CoachingTone.allCases) { tone in
                        Text(tone.rawValue).tag(tone)
                    }
                }

                SettingsTextListEditor(
                    title: "Important notes for your coach",
                    values: profile.importantNotes,
                    placeholder: "Add one note per line.",
                    multiline: true
                )
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(BrandColors.charcoal)
        }
    }

    private func measurementField(title: String, text: Binding<String>, isValid: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
            TextField("Optional", text: text)
                .keyboardType(.decimalPad)
                .fieldStyle()
                .accessibilityLabel(title)
            if !isValid {
                Text("Enter a number greater than zero, or leave this blank.")
                    .font(.footnote)
                    .foregroundStyle(BrandColors.error)
            }
        }
    }

    private var measurementInputsAreValid: Bool {
        isOptionalMeasurementValid(heightInput) && isOptionalMeasurementValid(weightInput)
    }

    private func isOptionalMeasurementValid(_ input: String) -> Bool {
        input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || (NutritionNumber.parse(input).map { $0 > 0 } ?? false)
    }

    private func loadMeasurementInputs() {
        let units = settings?.unitSystem ?? .metric
        heightInput = profile?.heightCm.map { NutritionNumber.format(units == .imperial ? $0 / 2.54 : $0) } ?? ""
        weightInput = profile?.currentWeightKg.map { NutritionNumber.format(units == .imperial ? $0 * 2.2046226218 : $0) } ?? ""
        originalHeightInput = heightInput
        originalWeightInput = weightInput
        heightWasEdited = false
        weightWasEdited = false
    }

    private func convertMeasurementInputs(to newUnits: UnitSystem) {
        if !heightWasEdited {
            heightInput = profile?.heightCm.map { NutritionNumber.format(newUnits == .imperial ? $0 / 2.54 : $0) } ?? ""
        } else if let value = NutritionNumber.parse(heightInput) {
            heightInput = NutritionNumber.format(newUnits == .imperial ? value / 2.54 : value * 2.54)
        }
        if !weightWasEdited {
            weightInput = profile?.currentWeightKg.map { NutritionNumber.format(newUnits == .imperial ? $0 * 2.2046226218 : $0) } ?? ""
        } else if let value = NutritionNumber.parse(weightInput) {
            weightInput = NutritionNumber.format(newUnits == .imperial ? value * 2.2046226218 : value / 2.2046226218)
        }
    }

    private func workoutPreferences(profile: Binding<UserProfile>) -> some View {
        SectionPanel(title: "Workout Preferences", subtitle: "Tune where, how, and what Velora plans around.") {
            VStack(spacing: 16) {
                Picker("Location", selection: profile.workoutLocation) {
                    ForEach(WorkoutLocation.allCases) { location in
                        Text(location.rawValue).tag(location)
                    }
                }

                Picker("Experience", selection: profile.trainingExperience) {
                    ForEach(TrainingExperience.allCases) { experience in
                        Text(experience.rawValue).tag(experience)
                    }
                }

                Picker("Fitness level", selection: profile.currentFitnessLevel) {
                    ForEach(CurrentFitnessLevel.allCases) { level in
                        Text(level.rawValue).tag(level)
                    }
                }

                settingsStepper(
                    title: "Preferred duration",
                    value: Binding(
                        get: { profile.wrappedValue.preferredWorkoutDurationMinutes },
                        set: { profile.wrappedValue.preferredWorkoutDurationMinutes = UserProfile.clampedWorkoutDuration($0) }
                    ),
                    range: 5...120,
                    step: 5,
                    suffix: " min"
                )

                settingsStepper(
                    title: "Weekly target",
                    value: Binding(
                        get: { profile.wrappedValue.weeklyWorkoutTarget },
                        set: { profile.wrappedValue.weeklyWorkoutTarget = UserProfile.clampedWeeklyWorkoutTarget($0) }
                    ),
                    range: 1...7,
                    step: 1,
                    suffix: "x"
                )

                SettingsMultiChoice(
                    title: "Equipment",
                    values: Binding(
                        get: { Set(profile.wrappedValue.availableEquipment.compactMap(WorkoutEquipment.init(rawValue:))) },
                        set: { profile.wrappedValue.availableEquipment = $0.map(\.rawValue).sorted() }
                    ),
                    options: WorkoutEquipment.allCases,
                    label: \.rawValue
                )

                SettingsMultiChoice(
                    title: "Focus areas",
                    values: Binding(
                        get: { Set(profile.wrappedValue.preferredFocusAreas.compactMap(WorkoutFocusArea.init(rawValue:))) },
                        set: { profile.wrappedValue.preferredFocusAreas = $0.map(\.rawValue).sorted() }
                    ),
                    options: WorkoutFocusArea.allCases,
                    label: \.rawValue
                )

                settingsTextList(title: "Preferred exercises", values: profile.preferredExercises, placeholder: "Rows, dead bugs, incline push-ups")
                settingsTextList(title: "Disliked exercises", values: profile.dislikedExercises, placeholder: "Burpees, jump lunges")

                VStack(alignment: .leading, spacing: 8) {
                    Text("Workout limitations")
                        .font(.callout.weight(.semibold))
                    TextEditor(text: profile.workoutLimitationsNote)
                        .accessibilityLabel("Workout limitations")
                        .frame(minHeight: 86)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(BrandColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(BrandColors.sage.opacity(0.7), lineWidth: 1)
                        )
                }
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(BrandColors.charcoal)
        }
    }

    private var account: some View {
        SectionPanel(title: "Account", subtitle: appState.authenticatedUser?.email ?? "Signed in") {
            Button(role: .destructive) {
                if hasUnsavedChanges { isShowingSignOutConfirmation = true }
                else { Task { await signOut() } }
            } label: {
                Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                    .font(.callout.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func signOut() async {
        await appState.signOut()
        dismiss()
    }

    private var canUpdatePassword: Bool {
        !isUpdatingPassword
            && !newPassword.isEmpty
            && !confirmNewPassword.isEmpty
    }

    private func saveSettings() async {
        guard let settings, let profile, measurementInputsAreValid else {
            return
        }

        isSaving = true
        defer { isSaving = false }

        do {
            try await appState.saveSettings(settings)
            var profileToSave = profile
            profileToSave.targetBodyDirection = settings.goal
            let height = NutritionNumber.parse(heightInput)
            let weight = NutritionNumber.parse(weightInput)
            // Preserve exact stored values when the displayed, rounded measurement was not edited.
            if heightWasEdited { profileToSave.heightCm = height.map { settings.unitSystem == .imperial ? $0 * 2.54 : $0 } }
            if weightWasEdited { profileToSave.currentWeightKg = weight.map { settings.unitSystem == .imperial ? $0 / 2.2046226218 : $0 } }
            profileToSave.displayName = profileToSave.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            profileToSave.updatedAt = .now
            try await appState.saveProfilePreferences(profileToSave)
            self.profile = appState.profile
            originalSettings = settings
            originalProfile = self.profile
            loadMeasurementInputs()
            statusIsError = false
            statusMessage = "Settings saved"
        } catch {
            statusIsError = true
            statusMessage = error.localizedDescription
        }
    }

    private func updatePassword() async {
        guard canUpdatePassword else {
            return
        }

        guard newPassword.count >= 8 else {
            passwordStatusMessage = "Password must be at least 8 characters."
            return
        }

        guard newPassword == confirmNewPassword else {
            passwordStatusMessage = "Password confirmation does not match."
            return
        }

        isUpdatingPassword = true
        passwordStatusMessage = nil
        defer { isUpdatingPassword = false }

        do {
            let authService = try AuthService()
            try await authService.updatePassword(newPassword)
            newPassword = ""
            confirmNewPassword = ""
            passwordStatusMessage = "Password updated."
        } catch {
            passwordStatusMessage = error.localizedDescription
        }
    }

    private func settingsStepper(
        title: String,
        value: Binding<Int>,
        range: ClosedRange<Int>,
        step: Int,
        suffix: String
    ) -> some View {
        Stepper(value: value, in: range, step: step) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value.wrappedValue)\(suffix)")
                    .foregroundStyle(BrandColors.violet)
            }
        }
    }

    private func settingsTextList(title: String, values: Binding<[String]>, placeholder: String) -> some View {
        SettingsTextListEditor(title: title, values: values, placeholder: placeholder)
    }
}

private struct SettingsTextListEditor: View {
    var title: String
    @Binding var values: [String]
    var placeholder: String
    var multiline = false
    @State private var draft: String

    init(title: String, values: Binding<[String]>, placeholder: String, multiline: Bool = false) {
        self.title = title
        _values = values
        self.placeholder = placeholder
        self.multiline = multiline
        _draft = State(initialValue: values.wrappedValue.joined(separator: multiline ? "\n" : ", "))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.callout.weight(.semibold))
            if multiline {
                TextEditor(text: $draft)
                    .frame(minHeight: 100)
                    .scrollContentBackground(.hidden)
                    .fieldStyle()
                    .accessibilityLabel(title)
            } else {
                TextField(placeholder, text: $draft)
                    .textInputAutocapitalization(.sentences)
                    .fieldStyle()
                    .accessibilityLabel(title)
            }
            Text(multiline ? placeholder : "Separate items with commas.")
                .font(.footnote)
                .foregroundStyle(BrandColors.charcoal.opacity(0.8))
        }
        .onChange(of: draft) { _, value in
            values = parsed(value)
        }
        .onChange(of: values) { _, value in
            if parsed(draft) != value {
                draft = value.joined(separator: multiline ? "\n" : ", ")
            }
        }
    }

    private func parsed(_ value: String) -> [String] {
        value.components(separatedBy: multiline ? .newlines : CharacterSet(charactersIn: ","))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

private struct SettingsMultiChoice<Option: Identifiable & Hashable>: View {
    var title: String
    @Binding var values: Set<Option>
    var options: [Option]
    var label: KeyPath<Option, String>

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.callout.weight(.semibold))

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 10)], spacing: 10) {
                ForEach(options) { option in
                    Button {
                        toggle(option)
                    } label: {
                        Label(option[keyPath: label], systemImage: values.contains(option) ? "checkmark.circle.fill" : "circle")
                            .font(.caption.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .padding(.horizontal, 8)
                    }
                    .foregroundStyle(values.contains(option) ? .white : BrandColors.evergreen)
                    .background(values.contains(option) ? BrandColors.buttonFill : BrandColors.sage.opacity(0.22))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(values.contains(option) ? BrandColors.gold.opacity(0.65) : BrandColors.sage.opacity(0.75), lineWidth: 1)
                    )
                    .accessibilityValue(values.contains(option) ? "Selected" : "Not selected")
                    .accessibilityAddTraits(values.contains(option) ? [.isSelected] : [])
                }
            }
        }
    }

    private func toggle(_ option: Option) {
        if values.contains(option) {
            values.remove(option)
        } else if option[keyPath: label] == "None" {
            values = [option]
        } else {
            values = Set(values.filter { $0[keyPath: label] != "None" })
            values.insert(option)
        }
    }
}
