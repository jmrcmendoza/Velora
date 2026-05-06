import Foundation

@MainActor
final class AppState: ObservableObject {
    @Published var hasCompletedOnboarding = false
    @Published var authenticatedUser: AuthenticatedUser?
    @Published var profile = UserProfile.empty
    @Published var healthSnapshot = HealthSnapshot.placeholder
    @Published var healthTrends = HealthTrendSummary.placeholder
    @Published var healthDataState = HealthDataState.sample
    @Published var coachSyncStatus = "Daily coaching ready"
    @Published var coachCards = CoachCard.placeholderCards
    @Published var mealRecords: [MealRecord] = []
    @Published var mealSyncStatus = "Meals ready"
    @Published var latestCheckIn: CheckIn?
    @Published var checkInSyncStatus = "Workout context ready"
    @Published var dietCoachResult: DietCoachResult?
    @Published var dietCoachResultStatus = "Diet Coach ready"
    @Published var workoutCoachResult: WorkoutCoachResult?
    @Published var workoutCoachResultStatus = "Workout ready"

    private let healthService: HealthServicing
    private let coachServiceFactory: () throws -> CoachServicing
    private let mealRecordSyncFactory: () throws -> MealRecordSyncing
    private let mealEstimatingFactory: () throws -> MealEstimating
    private let checkInSyncFactory: () throws -> CheckInSyncing
    private let coachingResultFactory: () throws -> CoachingResultGenerating

    init(
        healthService: HealthServicing = HealthKitService(),
        coachServiceFactory: @escaping () throws -> CoachServicing = { try DailyCoachService() },
        mealRecordSyncFactory: @escaping () throws -> MealRecordSyncing = { try MealRecordSyncService() },
        mealEstimatingFactory: @escaping () throws -> MealEstimating = { try EdgeMealEstimationService() },
        checkInSyncFactory: @escaping () throws -> CheckInSyncing = { try CheckInSyncService() },
        coachingResultFactory: @escaping () throws -> CoachingResultGenerating = { try CoachingResultService() }
    ) {
        self.healthService = healthService
        self.coachServiceFactory = coachServiceFactory
        self.mealRecordSyncFactory = mealRecordSyncFactory
        self.mealEstimatingFactory = mealEstimatingFactory
        self.checkInSyncFactory = checkInSyncFactory
        self.coachingResultFactory = coachingResultFactory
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
            healthTrends = try await healthService.fetchRecentTrends(days: 30)
            healthDataState = .appleHealth
        } catch {
            healthDataState = .unavailable(error.localizedDescription)
            healthTrends = .placeholder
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

    func saveReviewedMeal(imageData: Data, details: String) async throws {
        let mealId = UUID()
        let estimate = try await mealEstimate(for: imageData, details: details)
        let meal = MealRecord(
            id: mealId,
            capturedAt: .now,
            photoPath: saveLocalMealPhoto(imageData, mealId: mealId),
            rawEstimate: estimate,
            finalUserEditedValues: estimate,
            healthKitWriteStatus: .notRequested
        )

        try await saveMeal(meal)
    }

    private func saveLocalMealPhoto(_ imageData: Data, mealId: UUID) -> String? {
        do {
            let directory = try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            .appendingPathComponent("MealPhotos", isDirectory: true)

            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

            let fileURL = directory.appendingPathComponent("\(mealId.uuidString).jpg")
            try imageData.write(to: fileURL, options: [.atomic])
            return fileURL.path
        } catch {
            mealSyncStatus = "Meal photo could not be saved locally"
            return nil
        }
    }

    private func mealEstimate(for imageData: Data, details: String) async throws -> MealEstimateResult {
        if AppConfig.isAICoachingEnabled {
            mealSyncStatus = "Estimating meal"
            let mealEstimating = try mealEstimatingFactory()
            return try await mealEstimating.estimateMeal(from: imageData, details: details, profile: profile)
        }

        return MealEstimateResult(
            mealName: details,
            servingsText: "",
            caloriesKcal: 0,
            proteinG: 0,
            carbsG: 0,
            fatG: 0,
            confidence: 0,
            assumptions: ["AI meal estimates are off for testing."]
        )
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

    func refreshLatestCheckIn() async {
        guard let authenticatedUser else {
            return
        }

        do {
            checkInSyncStatus = "Loading workout context"
            let checkInSync = try checkInSyncFactory()
            latestCheckIn = try await checkInSync.fetchLatestCheckIn(for: authenticatedUser.id)
            checkInSyncStatus = latestCheckIn == nil ? "No workout context yet" : "Workout context updated"
        } catch {
            checkInSyncStatus = error.localizedDescription
        }
    }

    func saveCheckIn(_ checkIn: CheckIn) async throws {
        let checkInSync = try checkInSyncFactory()
        try await checkInSync.saveCheckIn(checkIn)
        latestCheckIn = checkIn
        checkInSyncStatus = "Workout context saved"
        workoutCoachResult = nil
        workoutCoachResultStatus = "Workout ready"
    }

    func refreshDietCoachResult() async {
        guard let authenticatedUser else {
            return
        }

        do {
            dietCoachResultStatus = "Loading Diet Coach"
            let service = try coachingResultFactory()
            dietCoachResult = try await service.generateDietResult(
                userId: authenticatedUser.id,
                profile: profile,
                healthSnapshot: healthSnapshot,
                meals: mealRecords,
                latestCheckIn: latestCheckIn
            )
            dietCoachResultStatus = dietCoachResult?.model == "local-rules-v1" ? "Local guidance ready" : "AI guidance ready"
        } catch {
            dietCoachResultStatus = error.localizedDescription
        }
    }

    func refreshWorkoutCoachResult() async {
        guard let authenticatedUser, let latestCheckIn else {
            return
        }

        do {
            workoutCoachResultStatus = "Loading workout"
            let service = try coachingResultFactory()
            workoutCoachResult = try await service.generateWorkoutResult(
                userId: authenticatedUser.id,
                profile: profile,
                healthSnapshot: healthSnapshot,
                latestCheckIn: latestCheckIn
            )
            workoutCoachResultStatus = workoutCoachResult?.model == "local-rules-v1" ? "Local workout ready" : "AI workout ready"
        } catch {
            workoutCoachResultStatus = error.localizedDescription
        }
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
