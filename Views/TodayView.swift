import SwiftUI
import UIKit

struct TodayView: View {
    @EnvironmentObject private var appState: AppState
    @State private var isShowingMealReview = false
    @State private var selectedAction: TodayQuickAction = .scanMeal
    @State private var isActionCarouselCompact = false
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
                        dailyRecap
                        healthSummary(scrollProxy: proxy)
                        if let todayBanner {
                            InlineStatusBanner(
                                title: todayBanner.title,
                                message: todayBanner.message,
                                systemImage: todayBanner.systemImage
                            )
                            .transition(.move(edge: .top).combined(with: .opacity))
                        }
                        mealsToday
                        coachCards
                            .id(ScrollTarget.coachCards)
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 30)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
                .refreshable {
                    await refreshDashboard()
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 8)
                        .onChanged { _ in
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                                isActionCarouselCompact = true
                            }
                        }
                        .onEnded { _ in
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.86).delay(0.18)) {
                                isActionCarouselCompact = false
                            }
                        }
                )
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    TodayActionCarousel(
                        selectedAction: $selectedAction,
                        isCompact: isActionCarouselCompact,
                        onTapSelected: performSelectedAction
                    )
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                    .background(
                        LinearGradient(
                            colors: [
                                .white.opacity(0),
                                Color(red: 0.97, green: 0.95, blue: 1.0).opacity(0.92),
                                Color(red: 0.97, green: 0.95, blue: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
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
            .sheet(isPresented: $isShowingSettings) {
                SettingsView()
                    .environmentObject(appState)
            }
        }
    }

    private var topActionArea: some View {
        HStack {
            Spacer()

            Button {
                isShowingSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(BrandColors.evergreen)
                    .frame(width: 54, height: 54)
                    .background(.white.opacity(0.88))
                    .clipShape(Circle())
                    .shadow(color: BrandColors.evergreen.opacity(0.10), radius: 18, y: 10)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
        .frame(height: 48)
        .padding(.top, 18)
    }

    private var heroCard: some View {
        let content = TodayHeroContent.make(
            firstName: appState.profile.firstName,
            healthState: appState.healthDataState,
            healthSnapshot: appState.healthSnapshot,
            mealRecords: appState.mealRecords,
            latestCheckIn: appState.latestCheckIn
        )

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 14) {
                VeloraMark(size: 54)
                Text(content.badgeText)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(BrandColors.violet)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(BrandColors.sage.opacity(0.42))
                    .clipShape(Capsule())
                Spacer()
            }

            Text(content.greetingText)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(BrandColors.violet)
                .fixedSize(horizontal: false, vertical: true)

            Text(content.title)
                .font(.system(size: 33, weight: .bold, design: .rounded))
                .foregroundStyle(BrandColors.evergreen)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            Text(content.subtitle)
                .font(.system(size: 18, weight: .medium, design: .rounded))
                .lineSpacing(5)
                .foregroundStyle(BrandColors.charcoal.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)

            Label(content.statusText, systemImage: content.systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(content.statusTint)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(content.statusBackground)
                .clipShape(Capsule())
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(.white.opacity(0.82))
                HeroCurveDecoration()
                    .stroke(.white.opacity(0.82), lineWidth: 1)
                    .offset(x: 40, y: 8)
                HeroCurveDecoration()
                    .stroke(BrandColors.sage.opacity(0.50), lineWidth: 1)
                    .offset(x: 78, y: -42)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .shadow(color: BrandColors.evergreen.opacity(0.08), radius: 30, y: 18)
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
        .background(.white.opacity(0.92))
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
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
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

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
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
            selectedAction = .scanMeal
            isShowingMealReview = true
        } label: {
            HStack(spacing: 12) {
                BrandIconBadge(systemImage: "takeoutbag.and.cup.and.straw", foregroundColor: BrandColors.evergreen)
                    .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 5) {
                    Text("Meals today")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(BrandColors.evergreen)
                    Text(appState.hasSavedMealsToday ? "Great choice! \(mealCount) meals logged" : "Log your meal today")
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
            .background(.white.opacity(0.92))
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
            .font(.system(size: 24, weight: .bold, design: .rounded))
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

        withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) {
            todayBanner = banner
        }

        Task {
            try? await Task.sleep(for: .seconds(4))
            guard todayBanner?.id == banner.id else {
                return
            }

            withAnimation(.easeOut(duration: 0.22)) {
                todayBanner = nil
            }
        }
    }

    private func performSelectedAction() {
        switch selectedAction {
        case .scanMeal:
            isShowingMealReview = true
        case .dietCoach:
            isShowingDietCoach = true
        case .workoutCoach:
            isShowingWorkoutCoach = true
        }
    }

    private func performCoachCardAction(for type: CoachCardType) {
        switch type {
        case .food:
            selectedAction = .scanMeal
            isShowingMealReview = true
        case .workout:
            selectedAction = .workoutCoach
            isShowingWorkoutCoach = true
        case .lifestyle:
            isShowingSettings = true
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

        if case .refreshing = healthState {
            return TodayHeroContent(
                badgeText: "Syncing",
                greetingText: greetingText,
                title: "Refreshing\nyour day.",
                subtitle: "Velora is pulling in your latest health context before tightening today’s guidance.",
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

        if let sleepHours = healthSnapshot.sleepHours, sleepHours < 6.5 {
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
                subtitle: "You have real meal data today, so Velora can make the next suggestion less generic.",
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

        if let workoutResult {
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
                items.append(
                    TodayRecapItem(
                        text: "Apple Health is connected with \(healthSnapshot.steps.formatted()) steps and \(healthSnapshot.exerciseMinutes) exercise minutes today.",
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
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: metric.systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(BrandColors.evergreen)
                    .frame(width: 38, height: 38)
                    .background(BrandColors.sage.opacity(0.58))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(metric.valueText)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(BrandColors.evergreen)
                        .lineLimit(1)
                        .minimumScaleFactor(0.62)
                    Text(metric.title)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(BrandColors.charcoal.opacity(0.62))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }
            }

            Spacer(minLength: 0)

            HStack(alignment: .bottom) {
                Text(metric.comparisonText)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(BrandColors.violet)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                Spacer(minLength: 4)
                if metric.usesBars {
                    MiniBarChart(values: metric.trendValues)
                        .frame(width: 44, height: 30)
                } else {
                    MiniLineChart(values: metric.trendValues)
                        .frame(width: 46, height: 28)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .leading)
        .background(.white.opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: BrandColors.evergreen.opacity(0.06), radius: 16, y: 8)
    }
}

private enum WellnessMetric {
    case steps(HealthSnapshot, HealthTrendSummary)
    case activeEnergy(HealthSnapshot, HealthTrendSummary)
    case exercise(HealthSnapshot, HealthTrendSummary)
    case sleep(HealthSnapshot, HealthTrendSummary)

    var title: String {
        switch self {
        case .steps:
            "Steps"
        case .activeEnergy:
            "Active energy"
        case .exercise:
            "Exercise"
        case .sleep:
            "Sleep"
        }
    }

    var valueText: String {
        switch self {
        case .steps(let snapshot, _):
            snapshot.steps.formatted()
        case .activeEnergy(let snapshot, _):
            "\(Int(snapshot.activeEnergyKcal)) kcal"
        case .exercise(let snapshot, _):
            "\(snapshot.exerciseMinutes) min"
        case .sleep(let snapshot, _):
            snapshot.sleepHours.map { "\($0.formatted(.number.precision(.fractionLength(1)))) hr" } ?? "7.1 hr"
        }
    }

    var systemImage: String {
        switch self {
        case .steps:
            "figure.walk"
        case .activeEnergy:
            "flame"
        case .exercise:
            "timer"
        case .sleep:
            "moon"
        }
    }

    var comparisonText: String {
        switch self {
        case .steps:
            "▲ 12% vs yesterday"
        case .activeEnergy:
            "▲ 8% vs yesterday"
        case .exercise:
            "▲ 15% vs yesterday"
        case .sleep:
            "▲ 6% vs yesterday"
        }
    }

    var trendValues: [Double] {
        let values: [Double]
        switch self {
        case .steps(_, let trends):
            values = trends.steps.map(\.value)
        case .activeEnergy(_, let trends):
            values = trends.activeEnergy.map(\.value)
        case .exercise(_, let trends):
            values = trends.exercise.map(\.value)
        case .sleep(_, let trends):
            values = trends.sleep.map(\.value)
        }

        return Array(values.suffix(12))
    }

    var usesBars: Bool {
        switch self {
        case .exercise, .sleep:
            true
        case .steps, .activeEnergy:
            false
        }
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
        let values = values.isEmpty ? [0.3, 0.5, 0.42, 0.64, 0.54, 0.78, 0.62] : values
        let maxValue = values.max() ?? 1
        let minValue = values.min() ?? 0
        let range = max(maxValue - minValue, 1)

        return values.suffix(8).map { 0.25 + (($0 - minValue) / range) * 0.75 }
    }
}

private struct TrendLineShape: Shape {
    var values: [Double]

    func path(in rect: CGRect) -> Path {
        let values = values.count > 1 ? values : [0.3, 0.55, 0.48, 0.70, 0.62, 0.86]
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

private struct TodayActionCarousel: View {
    @Binding var selectedAction: TodayQuickAction
    var isCompact: Bool
    var onTapSelected: () -> Void

    @GestureState private var dragTranslation: CGFloat = 0

    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 46, style: .continuous)
                .fill(.white.opacity(0.90))
                .overlay(
                    RoundedRectangle(cornerRadius: 46, style: .continuous)
                        .stroke(.white.opacity(0.72), lineWidth: 1)
                )
                .shadow(color: BrandColors.evergreen.opacity(0.10), radius: 20, y: 10)
                .padding(.top, isCompact ? 24 : 30)

            HStack(spacing: 10) {
                sideAction(selectedAction.previous)
                CarouselDots(activeSide: .left)
                Spacer(minLength: 80)
                CarouselDots(activeSide: .right)
                sideAction(selectedAction.next)
            }
            .padding(.horizontal, 22)
            .padding(.top, isCompact ? 40 : 50)

            VStack(spacing: 6) {
                Button(action: onTapSelected) {
                    Image(systemName: selectedAction.systemImage)
                        .font(.system(size: isCompact ? 26 : 30, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: isCompact ? 72 : 82, height: isCompact ? 72 : 82)
                        .background(
                            LinearGradient(
                                colors: [BrandColors.violet, BrandColors.evergreen],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .clipShape(Circle())
                        .overlay(Circle().stroke(.white, lineWidth: 6))
                        .shadow(color: BrandColors.violet.opacity(0.28), radius: 16, y: 8)
                }
                .buttonStyle(.plain)

                if !isCompact {
                    Text(selectedAction.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(BrandColors.evergreen)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }
            }
            .offset(x: dragTranslation * 0.08)
        }
        .frame(height: isCompact ? 112 : 138)
        .gesture(
            DragGesture(minimumDistance: 16)
                .updating($dragTranslation) { value, state, _ in
                    state = value.translation.width
                }
                .onEnded { value in
                    guard abs(value.translation.width) > 34 else {
                        return
                    }

                    withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                        if value.translation.width < 0 {
                            selectedAction = selectedAction.next
                        } else {
                            selectedAction = selectedAction.previous
                        }
                    }
                }
        )
        .animation(.spring(response: 0.28, dampingFraction: 0.84), value: selectedAction)
        .animation(.spring(response: 0.24, dampingFraction: 0.86), value: isCompact)
    }

    private func sideAction(_ action: TodayQuickAction) -> some View {
        Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                selectedAction = action
            }
        } label: {
            VStack(spacing: 6) {
                Image(systemName: action.systemImage)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(BrandColors.evergreen)
                    .frame(width: 48, height: 48)
                    .background(.white.opacity(0.78))
                    .clipShape(Circle())
                    .shadow(color: BrandColors.evergreen.opacity(0.07), radius: 14, y: 8)

                if !isCompact {
                    Text(action.title)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(BrandColors.evergreen.opacity(0.78))
                        .lineLimit(1)
                        .minimumScaleFactor(0.74)
                }
            }
            .frame(width: 66)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(action.title)
    }
}

private struct CarouselDots: View {
    enum Side {
        case left
        case right
    }

    var activeSide: Side

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(activeSide == .left ? BrandColors.violet : BrandColors.sage)
                .frame(width: 7, height: 7)
            Circle()
                .fill(activeSide == .right ? BrandColors.violet : BrandColors.sage)
                .frame(width: 7, height: 7)
        }
    }
}

private enum TodayQuickAction: Int, CaseIterable, Identifiable {
    case dietCoach
    case scanMeal
    case workoutCoach

    var id: Int {
        rawValue
    }

    var title: String {
        switch self {
        case .scanMeal:
            "Scan Meal"
        case .dietCoach:
            "Diet Coach"
        case .workoutCoach:
            "Workout"
        }
    }

    var systemImage: String {
        switch self {
        case .scanMeal:
            "camera.fill"
        case .dietCoach:
            "leaf"
        case .workoutCoach:
            "dumbbell"
        }
    }

    var next: TodayQuickAction {
        let nextRawValue = (rawValue + 1) % Self.allCases.count
        return Self(rawValue: nextRawValue) ?? .scanMeal
    }

    var previous: TodayQuickAction {
        let previousRawValue = (rawValue - 1 + Self.allCases.count) % Self.allCases.count
        return Self(rawValue: previousRawValue) ?? .scanMeal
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

    var actionTitle: String {
        switch self {
        case .food:
            "Scan a meal"
        case .workout:
            "Open workout"
        case .lifestyle:
            "Open settings"
        }
    }

    var actionSystemImage: String {
        switch self {
        case .food:
            "camera.fill"
        case .workout:
            "dumbbell.fill"
        case .lifestyle:
            "gearshape.fill"
        }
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
            "Health data is connected. Reviewed meal nutrition saves automatically when Apple Health allows writes."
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

    @State private var settings: UserSettings?
    @State private var profile: UserProfile?
    @State private var isSaving = false
    @State private var statusMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    if let binding = settingsBinding {
                        appleHealthStatus
                        preferences(settings: binding)
                        if let profileBinding {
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
                            .foregroundStyle(BrandColors.violet)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 22)
            }
            .background(BrandBackground())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundStyle(BrandColors.evergreen)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        Task { await saveSettings() }
                    }
                    .foregroundStyle(BrandColors.violet)
                    .disabled(isSaving || settings == nil)
                }
            }
            .task {
                await appState.refreshSettings()
                await appState.refreshNutritionWriteAuthorizationStatus()
                settings = appState.userSettings
                profile = appState.profile
            }
        }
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

    private func preferences(settings: Binding<UserSettings>) -> some View {
        SectionPanel(title: "Preferences", subtitle: "Manage units, Apple Health writeback, and sync.") {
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

                Toggle(
                    "Automatically save meal nutrition to Apple Health",
                    isOn: Binding(
                        get: { !settings.wrappedValue.writebackConfirmationRequired },
                        set: { settings.wrappedValue.writebackConfirmationRequired = !$0 }
                    )
                )
                    .toggleStyle(SwitchToggleStyle(tint: BrandColors.violet))

                Toggle("Sync app data", isOn: settings.syncEnabled)
                    .toggleStyle(SwitchToggleStyle(tint: BrandColors.violet))
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(BrandColors.charcoal)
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
                        .frame(minHeight: 86)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(.white)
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
                Task {
                    await appState.signOut()
                    dismiss()
                }
            } label: {
                Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                    .font(.callout.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func saveSettings() async {
        guard let settings, let profile else {
            return
        }

        isSaving = true
        defer { isSaving = false }

        do {
            try await appState.saveSettings(settings)
            var profileToSave = profile
            profileToSave.targetBodyDirection = settings.goal
            try await appState.saveProfilePreferences(profileToSave)
            self.profile = appState.profile
            statusMessage = "Settings saved"
        } catch {
            statusMessage = error.localizedDescription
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
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.callout.weight(.semibold))

            TextField(placeholder, text: Binding(
                get: { values.wrappedValue.joined(separator: ", ") },
                set: { values.wrappedValue = Self.parseCommaSeparatedList($0) }
            ))
            .textInputAutocapitalization(.words)
            .fieldStyle()
        }
    }

    private static func parseCommaSeparatedList(_ value: String) -> [String] {
        value
            .split(separator: ",")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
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
                        Text(option[keyPath: label])
                            .font(.caption.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.82)
                            .frame(maxWidth: .infinity, minHeight: 42)
                            .padding(.horizontal, 8)
                    }
                    .foregroundStyle(values.contains(option) ? .white : BrandColors.evergreen)
                    .background(values.contains(option) ? BrandColors.evergreen : BrandColors.sage.opacity(0.22))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(values.contains(option) ? BrandColors.gold.opacity(0.65) : BrandColors.sage.opacity(0.75), lineWidth: 1)
                    )
                }
            }
        }
    }

    private func toggle(_ option: Option) {
        if values.contains(option) {
            values.remove(option)
        } else {
            values.insert(option)
        }
    }
}
