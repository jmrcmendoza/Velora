import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var appState: AppState
    @State private var isShowingMealReview = false
    @State private var selectedAction: TodayQuickAction = .scanMeal
    @State private var isActionCarouselCompact = false
    @State private var previewAction: TodayQuickAction?
    @State private var isShowingCheckIn = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        header
                        healthSummary
                        latestCheckIn
                        mealsToday
                        coachCards
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 24)
                    .padding(.bottom, 132)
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

                TodayActionCarousel(
                    selectedAction: $selectedAction,
                    isCompact: isActionCarouselCompact,
                    onTapSelected: performSelectedAction
                )
            }
            .background(BrandBackground())
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                await appState.refreshHealthSnapshot()
                await appState.refreshMeals()
                await appState.refreshLatestCheckIn()
                await appState.refreshDailyCoach()
            }
            .sheet(isPresented: $isShowingMealReview) {
                MealCaptureFlowView()
                    .environmentObject(appState)
            }
            .sheet(item: $previewAction) { action in
                QuickActionPreviewView(action: action)
            }
            .sheet(isPresented: $isShowingCheckIn) {
                CheckInView()
                    .environmentObject(appState)
            }
            .toolbar {
                Button {
                    Task {
                        await appState.refreshHealthSnapshot()
                        await appState.refreshMeals()
                        await appState.refreshLatestCheckIn()
                        await appState.refreshDailyCoach()
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .foregroundStyle(BrandColors.evergreen)
                }
            }
        }
    }

    private var latestCheckIn: some View {
        SectionPanel(title: "Latest Check-In", subtitle: appState.checkInSyncStatus) {
            if let checkIn = appState.latestCheckIn {
                MetricRow(label: "Today feels like", value: checkIn.summaryText)
                if !checkIn.notes.isEmpty {
                    Text(checkIn.notes)
                        .font(.subheadline)
                        .lineSpacing(2)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("Add a quick Check-In so coaching can understand your energy, hunger, stress, soreness, and available time.")
                    .font(.subheadline)
                    .lineSpacing(2)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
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

    private var healthSummary: some View {
        let snapshot = appState.healthSnapshot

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
        }
    }

    private var mealsToday: some View {
        let mealTotals = appState.todayMealTotals

        return SectionPanel(title: "Meals today", subtitle: appState.mealSubtitle) {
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

    private func performSelectedAction() {
        switch selectedAction {
        case .scanMeal:
            isShowingMealReview = true
        case .checkIn:
            isShowingCheckIn = true
        case .dietCoach, .workoutCoach:
            previewAction = selectedAction
        }
    }
}

private struct QuickActionPreviewView: View {
    @Environment(\.dismiss) private var dismiss
    var action: TodayQuickAction

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                BrandIconBadge(
                    systemImage: action.systemImage,
                    foregroundColor: .white,
                    backgroundColor: BrandColors.evergreen
                )

                VStack(alignment: .leading, spacing: 8) {
                    Text(action.title)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(BrandColors.evergreen)

                    Text(action.placeholderText)
                        .font(.callout)
                        .lineSpacing(2)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.74))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            .background(BrandBackground())
            .navigationTitle(action.title)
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
}

private struct TodayActionCarousel: View {
    @Binding var selectedAction: TodayQuickAction
    var isCompact: Bool
    var onTapSelected: () -> Void

    @GestureState private var dragTranslation: CGFloat = 0

    var body: some View {
        VStack(spacing: isCompact ? 8 : 10) {
            ZStack {
                ForEach(positionedActions) { item in
                    Button {
                        if item.action == selectedAction {
                            onTapSelected()
                        } else {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                                selectedAction = item.action
                            }
                        }
                    } label: {
                        actionItem(item)
                    }
                    .buttonStyle(.plain)
                    .offset(x: item.offset + dragTranslation * 0.12)
                    .zIndex(item.isSelected ? 2 : 1)
                    .accessibilityLabel(item.action.title)
                }
            }
            .frame(height: isCompact ? 48 : 66)

            if !isCompact {
                Text(selectedAction.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(BrandColors.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, isCompact ? 18 : 22)
        .padding(.top, isCompact ? 10 : 13)
        .padding(.bottom, isCompact ? 16 : 22)
        .frame(maxWidth: .infinity)
        .background {
            Rectangle()
                .fill(.white.opacity(0.90))
                .ignoresSafeArea(edges: .bottom)
        }
        .clipShape(Rectangle())
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundStyle(BrandColors.sage.opacity(0.58)),
            alignment: .top
        )
        .shadow(color: BrandColors.evergreen.opacity(isCompact ? 0.10 : 0.16), radius: isCompact ? 12 : 20, y: 8)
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
        .animation(.spring(response: 0.26, dampingFraction: 0.84), value: selectedAction)
        .animation(.spring(response: 0.24, dampingFraction: 0.86), value: isCompact)
    }

    private var positionedActions: [PositionedQuickAction] {
        TodayQuickAction.allCases.map { action in
            PositionedQuickAction(
                action: action,
                position: selectedAction.shortestPosition(to: action)
            )
        }
        .filter { abs($0.position) <= 1 }
        .sorted { abs($0.position) > abs($1.position) }
    }

    private func actionItem(_ item: PositionedQuickAction) -> some View {
        let isSelected = item.isSelected
        let iconSize: CGFloat = isSelected ? (isCompact ? 48 : 58) : (isCompact ? 34 : 40)
        let iconFont: CGFloat = isSelected ? (isCompact ? 19 : 22) : (isCompact ? 14 : 16)

        return VStack(spacing: 0) {
            Image(systemName: item.action.systemImage)
                .font(.system(size: iconFont, weight: .semibold))
                .foregroundStyle(isSelected ? .white : BrandColors.evergreen.opacity(0.72))
                .frame(width: iconSize, height: iconSize)
                .background(isSelected ? BrandColors.evergreen : BrandColors.sage.opacity(0.42))
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .frame(width: 64, height: isCompact ? 48 : 58)
        .opacity(item.opacity)
        .scaleEffect(item.scale)
    }
}

private struct PositionedQuickAction: Identifiable {
    var action: TodayQuickAction
    var position: Int

    var id: TodayQuickAction {
        action
    }

    var isSelected: Bool {
        position == 0
    }

    var offset: CGFloat {
        CGFloat(position) * 74
    }

    var opacity: Double {
        if isSelected {
            return 1
        }

        return abs(position) == 1 ? 0.72 : 0.42
    }

    var scale: CGFloat {
        if isSelected {
            return 1
        }

        return abs(position) == 1 ? 0.94 : 0.82
    }
}

private enum TodayQuickAction: Int, CaseIterable, Identifiable {
    case scanMeal
    case dietCoach
    case workoutCoach
    case checkIn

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
        case .checkIn:
            "Check-In"
        }
    }

    var systemImage: String {
        switch self {
        case .scanMeal:
            "camera.fill"
        case .dietCoach:
            "fork.knife"
        case .workoutCoach:
            "figure.strengthtraining.traditional"
        case .checkIn:
            "slider.horizontal.3"
        }
    }

    var placeholderText: String {
        switch self {
        case .scanMeal:
            "Capture a meal photo, add details, and save an estimate."
        case .dietCoach:
            "Diet coaching will use your profile, meals, goals, and important notes to suggest practical food choices."
        case .workoutCoach:
            "Workout coaching will use your goal, activity level, and Apple Health context to suggest movement for the day."
        case .checkIn:
            "Check-In will let you add current context like energy, hunger, soreness, schedule, and anything the coach should consider."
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

    func shortestPosition(to action: TodayQuickAction) -> Int {
        let count = Self.allCases.count
        let forward = (action.rawValue - rawValue + count) % count
        let backward = forward - count

        if abs(backward) < abs(forward) {
            return backward
        }

        return forward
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
