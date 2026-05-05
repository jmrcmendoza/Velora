import Foundation

@MainActor
final class AppState: ObservableObject {
    @Published var hasCompletedOnboarding = false
    @Published var authenticatedUser: AuthenticatedUser?
    @Published var profile = UserProfile.empty
    @Published var healthSnapshot = HealthSnapshot.placeholder
    @Published var healthDataState = HealthDataState.sample
    @Published var coachSyncStatus = "Daily coaching ready"
    @Published var coachCards = CoachCard.placeholderCards
    @Published var mealRecords: [MealRecord] = []
    @Published var mealSyncStatus = "Meals ready"

    private let healthService: HealthServicing
    private let coachServiceFactory: () throws -> CoachServicing
    private let mealRecordSyncFactory: () throws -> MealRecordSyncing

    init(
        healthService: HealthServicing = HealthKitService(),
        coachServiceFactory: @escaping () throws -> CoachServicing = { try DailyCoachService() },
        mealRecordSyncFactory: @escaping () throws -> MealRecordSyncing = { try MealRecordSyncService() }
    ) {
        self.healthService = healthService
        self.coachServiceFactory = coachServiceFactory
        self.mealRecordSyncFactory = mealRecordSyncFactory
    }

    func completeOnboarding(with profile: UserProfile, user: AuthenticatedUser) {
        authenticatedUser = user
        self.profile = profile
        hasCompletedOnboarding = true
    }

    func refreshHealthSnapshot() async {
        do {
            healthDataState = .refreshing
            try await healthService.requestAuthorization()
            healthSnapshot = try await healthService.fetchTodaySnapshot()
            healthDataState = .appleHealth
        } catch {
            healthDataState = .unavailable(error.localizedDescription)
        }
    }

    func refreshMeals() async {
        guard let authenticatedUser else {
            return
        }

        do {
            mealSyncStatus = "Loading meals"
            let mealRecordSync = try mealRecordSyncFactory()
            mealRecords = try await mealRecordSync.fetchMeals(for: authenticatedUser.id, on: .now)
            mealSyncStatus = mealRecords.isEmpty ? "No meals saved yet" : "Meals updated"
        } catch {
            mealSyncStatus = error.localizedDescription
        }
    }

    func saveMeal(_ meal: MealRecord) async throws {
        guard let authenticatedUser else {
            return
        }

        let mealRecordSync = try mealRecordSyncFactory()
        try await mealRecordSync.saveMeal(meal, for: authenticatedUser.id)
        mealRecords.insert(meal, at: 0)
        mealSyncStatus = "Meal saved"
    }

    var todayMealTotals: DietaryTotals {
        if mealRecords.isEmpty {
            return healthSnapshot.dietaryTotals
        }

        return mealRecords.dietaryTotals
    }

    var hasSavedMealsToday: Bool {
        !mealRecords.isEmpty
    }

    func refreshDailyCoach() async {
        guard authenticatedUser != nil else {
            return
        }

        guard healthDataState.canGenerateCoach else {
            coachSyncStatus = "Using sample cards"
            return
        }

        do {
            coachSyncStatus = "Loading daily coaching"
            let coachService = try coachServiceFactory()
            let generation = try await coachService.generateDailyCards(profile: profile, snapshot: healthSnapshot)
            coachCards = generation.cards
            coachSyncStatus = "Daily coaching updated"
        } catch {
            coachSyncStatus = error.localizedDescription
        }
    }
}

enum HealthDataState: Equatable {
    case sample
    case refreshing
    case appleHealth
    case unavailable(String)

    var canGenerateCoach: Bool {
        if case .appleHealth = self {
            return true
        }

        return false
    }
}
