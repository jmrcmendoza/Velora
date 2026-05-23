import Foundation

@MainActor
final class AppState: ObservableObject {
    @Published var hasCompletedOnboarding = false
    @Published var isRestoringSession = true
    @Published var authenticatedUser: AuthenticatedUser?
    @Published var profile = UserProfile.empty
    @Published var healthSnapshot = HealthSnapshot.placeholder
    @Published var healthTrends = HealthTrendSummary.placeholder
    @Published var healthDataState = HealthDataState.sample
    @Published var healthNutritionWriteStatus = HealthNutritionWriteAuthorizationStatus.deniedOrMissing(missing: [])
    @Published var userSettings: UserSettings?
    @Published var settingsSyncStatus = "Settings ready"
    @Published var coachSyncStatus = "Daily coaching ready"
    @Published var coachCards = CoachCard.placeholderCards
    @Published var mealRecords: [MealRecord] = []
    @Published var mealDetailTemplates: [MealDetailTemplate] = []
    @Published var mealSyncStatus = "Meals ready"
    @Published var latestCheckIn: CheckIn?
    @Published var checkInSyncStatus = "Workout context ready"
    @Published var dietCoachResult: DietCoachResult?
    @Published var dietCoachResultStatus = "Diet Coach ready"
    @Published var workoutCoachResult: WorkoutCoachResult?
    @Published var workoutCoachResultStatus = "Workout ready"
    @Published var workoutLog: WorkoutLog?
    @Published var workoutLogStatus = "Workout log ready"
    @Published var workoutMemorySummary = WorkoutMemorySummary.empty
    @Published var coachMemorySummary = CoachMemorySummary.empty

    private let healthService: HealthServicing
    private let coachServiceFactory: () throws -> CoachServicing
    private let profileSyncFactory: () throws -> ProfileSyncing
    private let mealRecordSyncFactory: () throws -> MealRecordSyncing
    private let mealDetailTemplateSyncFactory: () throws -> MealDetailTemplateSyncing
    private let mealPhotoStorageFactory: () throws -> MealPhotoStoring
    private let mealEstimatingFactory: () throws -> MealEstimating
    private let aiContextSyncFactory: () throws -> AIContextSyncing
    private let userSettingsSyncFactory: () throws -> UserSettingsSyncing
    private let authServiceFactory: () throws -> AuthServicing
    private let importantNotesSyncFactory: () throws -> ImportantNotesSyncing
    private let checkInSyncFactory: () throws -> CheckInSyncing
    private let coachingResultFactory: () throws -> CoachingResultGenerating
    private let workoutLogSyncFactory: () throws -> WorkoutLogSyncing
    private let coachMemorySyncFactory: () throws -> CoachMemorySyncing

    init(
        healthService: HealthServicing = HealthKitService(),
        coachServiceFactory: @escaping () throws -> CoachServicing = { try DailyCoachService() },
        profileSyncFactory: @escaping () throws -> ProfileSyncing = { try ProfileSyncService() },
        mealRecordSyncFactory: @escaping () throws -> MealRecordSyncing = { try MealRecordSyncService() },
        mealDetailTemplateSyncFactory: @escaping () throws -> MealDetailTemplateSyncing = { try MealDetailTemplateSyncService() },
        mealPhotoStorageFactory: @escaping () throws -> MealPhotoStoring = { try MealPhotoStorageService() },
        mealEstimatingFactory: @escaping () throws -> MealEstimating = { try EdgeMealEstimationService() },
        aiContextSyncFactory: @escaping () throws -> AIContextSyncing = { try AIContextSyncService() },
        userSettingsSyncFactory: @escaping () throws -> UserSettingsSyncing = { try UserSettingsSyncService() },
        authServiceFactory: @escaping () throws -> AuthServicing = { try AuthService() },
        importantNotesSyncFactory: @escaping () throws -> ImportantNotesSyncing = { try ImportantNotesSyncService() },
        checkInSyncFactory: @escaping () throws -> CheckInSyncing = { try CheckInSyncService() },
        coachingResultFactory: @escaping () throws -> CoachingResultGenerating = { try CoachingResultService() },
        workoutLogSyncFactory: @escaping () throws -> WorkoutLogSyncing = { try WorkoutLogSyncService() },
        coachMemorySyncFactory: @escaping () throws -> CoachMemorySyncing = { try CoachMemorySyncService() }
    ) {
        self.healthService = healthService
        self.coachServiceFactory = coachServiceFactory
        self.profileSyncFactory = profileSyncFactory
        self.mealRecordSyncFactory = mealRecordSyncFactory
        self.mealDetailTemplateSyncFactory = mealDetailTemplateSyncFactory
        self.mealPhotoStorageFactory = mealPhotoStorageFactory
        self.mealEstimatingFactory = mealEstimatingFactory
        self.aiContextSyncFactory = aiContextSyncFactory
        self.userSettingsSyncFactory = userSettingsSyncFactory
        self.authServiceFactory = authServiceFactory
        self.importantNotesSyncFactory = importantNotesSyncFactory
        self.checkInSyncFactory = checkInSyncFactory
        self.coachingResultFactory = coachingResultFactory
        self.workoutLogSyncFactory = workoutLogSyncFactory
        self.coachMemorySyncFactory = coachMemorySyncFactory
    }

    func restoreSessionIfAvailable() async {
        defer {
            isRestoringSession = false
        }

        do {
            let authService = try authServiceFactory()
            guard let user = await authService.restoreSessionUser() else {
                return
            }

            let profileSync = try profileSyncFactory()
            guard var restoredProfile = try await profileSync.fetchProfile(for: user.id) else {
                return
            }

            let importantNotesSync = try importantNotesSyncFactory()
            restoredProfile.importantNotes = try await importantNotesSync.fetchActiveNotes(for: user.id)
            completeOnboarding(with: restoredProfile, user: user)
            await refreshSettings()
        } catch {
            settingsSyncStatus = error.localizedDescription
        }
    }

    func completeOnboarding(with profile: UserProfile, user: AuthenticatedUser) {
        authenticatedUser = user
        self.profile = profile
        userSettings = UserSettings.defaults(for: user.id, goal: profile.targetBodyDirection)
        hasCompletedOnboarding = true
    }

    func refreshSettings() async {
        guard let authenticatedUser else {
            return
        }

        do {
            settingsSyncStatus = "Loading settings"
            let sync = try userSettingsSyncFactory()
            if let settings = try await sync.fetchSettings(for: authenticatedUser.id) {
                var syncedSettings = settings
                syncedSettings.goal = profile.targetBodyDirection
                userSettings = syncedSettings
            } else {
                let defaults = UserSettings.defaults(for: authenticatedUser.id, goal: profile.targetBodyDirection)
                try await sync.saveSettings(defaults)
                userSettings = defaults
            }
            settingsSyncStatus = "Settings updated"
        } catch {
            settingsSyncStatus = error.localizedDescription
            userSettings = userSettings ?? UserSettings.defaults(for: authenticatedUser.id, goal: profile.targetBodyDirection)
        }
    }

    func saveSettings(_ settings: UserSettings) async throws {
        let sync = try userSettingsSyncFactory()
        try await sync.saveSettings(settings)
        userSettings = settings
        let didChangeGoal = profile.targetBodyDirection != settings.goal
        profile.targetBodyDirection = settings.goal
        try await profileSyncFactory().upsertProfile(profile)
        if didChangeGoal {
            workoutCoachResult = nil
            workoutLog = nil
            workoutCoachResultStatus = "Workout ready"
            workoutLogStatus = "Workout log ready"
        }
        settingsSyncStatus = "Settings saved"
    }

    func saveProfilePreferences(_ updatedProfile: UserProfile) async throws {
        let shouldRefreshWorkout = profile.hasDifferentWorkoutPreferences(than: updatedProfile)
        profile = updatedProfile
        try await profileSyncFactory().upsertProfile(updatedProfile)
        try await aiContextSyncFactory().upsertContext(for: updatedProfile)
        if shouldRefreshWorkout {
            workoutCoachResult = nil
            workoutLog = nil
            workoutCoachResultStatus = "Workout ready"
            workoutLogStatus = "Workout log ready"
        }
        settingsSyncStatus = "Profile saved"
    }

    func saveMealAppleHealthWritebackPreference(isEnabled: Bool) async {
        guard let authenticatedUser else {
            return
        }

        var settings = userSettings ?? UserSettings.defaults(for: authenticatedUser.id, goal: profile.targetBodyDirection)
        guard settings.writebackConfirmationRequired == isEnabled else {
            return
        }

        settings.writebackConfirmationRequired = !isEnabled

        do {
            try await saveSettings(settings)
        } catch {
            settingsSyncStatus = error.localizedDescription
        }
    }

    var isMealAppleHealthWritebackEnabled: Bool {
        !(userSettings?.writebackConfirmationRequired ?? false)
    }

    private var appleHealthWritebackSuccessMessage: String? {
        switch healthNutritionWriteStatus {
        case .authorized:
            return "Meal saved to Apple Health."
        case .partial(_, let missing):
            let missingText = missing.prefix(3).joined(separator: ", ")
            let suffix = missing.count > 3 ? ", and \(missing.count - 3) more" : ""
            return "Meal saved to Apple Health for allowed nutrition fields. Missing access: \(missingText)\(suffix)."
        case .deniedOrMissing, .unavailable:
            return nil
        }
    }

    func refreshHealthSnapshot() async {
        await refreshNutritionWriteAuthorizationStatus()

        do {
            healthDataState = .refreshing
            try await healthService.requestReadAuthorizationIfNeeded()
            healthSnapshot = try await healthService.fetchTodaySnapshot()
            healthTrends = try await healthService.fetchRecentTrends(days: 30)
            healthDataState = .appleHealth
            await refreshNutritionWriteAuthorizationStatus()
        } catch {
            healthDataState = .unavailable(error.localizedDescription)
            healthTrends = .placeholder
            await refreshNutritionWriteAuthorizationStatus()
        }
    }

    func requestNutritionWriteAuthorization() async {
        do {
            try await healthService.requestNutritionWriteAuthorization()
            await refreshNutritionWriteAuthorizationStatus()
        } catch {
            healthNutritionWriteStatus = .unavailable(error.localizedDescription)
        }
    }

    func refreshNutritionWriteAuthorizationStatus() async {
        healthNutritionWriteStatus = await healthService.nutritionWriteAuthorizationStatus()
    }

    func refreshMeals() async {
        guard let authenticatedUser else {
            return
        }

        guard userSettings?.syncEnabled != false else {
            mealSyncStatus = mealRecords.isEmpty ? "Meal sync is off" : "Using meals on this device"
            return
        }

        do {
            mealSyncStatus = "Loading meals"
            let mealRecordSync = try mealRecordSyncFactory()
            let meals = try await mealRecordSync.fetchMeals(for: authenticatedUser.id, on: .now)
            mealRecords = await hydrateMealPhotos(meals)
            await syncMealAIContextIfNeeded()
            await refreshCoachMemory()
            mealSyncStatus = mealRecords.isEmpty ? "No meals saved yet" : "Meals updated"
        } catch {
            mealSyncStatus = error.localizedDescription
        }
    }

    func refreshMealDetailTemplates() async {
        guard let authenticatedUser else {
            return
        }

        guard userSettings?.syncEnabled != false else {
            mealDetailTemplates = []
            return
        }

        do {
            let sync = try mealDetailTemplateSyncFactory()
            mealDetailTemplates = try await sync.fetchTemplates(for: authenticatedUser.id, limit: 24)
        } catch {
            mealDetailTemplates = []
        }
    }

    func saveMeal(_ meal: MealRecord) async throws {
        guard let authenticatedUser else {
            return
        }

        guard userSettings?.syncEnabled != false else {
            mealRecords.insert(meal, at: 0)
            mealSyncStatus = "Meal saved on this device"
            return
        }

        let mealRecordSync = try mealRecordSyncFactory()
        try await mealRecordSync.saveMeal(meal, for: authenticatedUser.id)
        mealRecords.insert(meal, at: 0)
        await syncMealAIContextIfNeeded()
        await refreshCoachMemory()
        mealSyncStatus = "Meal saved"
    }

    func estimateReviewedMeal(imageData: Data, details: String) async throws -> MealEstimateResult {
        try await mealEstimate(for: imageData, details: details)
    }

    func saveReviewedMeal(
        imageData: Data,
        estimate: MealEstimateResult,
        reviewedValues: MealEstimateResult,
        mealDetails: String,
        writeToAppleHealth: Bool
    ) async throws -> MealSaveResult {
        guard let authenticatedUser else {
            return MealSaveResult(didSaveToAppleHealth: false, appleHealthMessage: nil)
        }

        let mealId = UUID()
        let capturedAt = Date()
        let localPhotoPath = saveLocalMealPhoto(imageData, mealId: mealId)
        let photoStoragePath = userSettings?.syncEnabled == false
            ? nil
            : try? await uploadMealPhoto(imageData, mealId: mealId, userId: authenticatedUser.id, capturedAt: capturedAt)
        var meal = MealRecord(
            id: mealId,
            capturedAt: capturedAt,
            localPhotoPath: localPhotoPath,
            photoStoragePath: photoStoragePath,
            rawEstimate: estimate,
            finalUserEditedValues: reviewedValues,
            healthKitWriteStatus: writeToAppleHealth ? .pendingReview : .notRequested,
            healthKitSampleIds: []
        )

        var healthWritebackError: Error?
        var healthWritebackMessage: String?
        if writeToAppleHealth {
            do {
                let sampleIds = try await healthService.writeMealNutrition(reviewedValues, at: capturedAt)
                meal.healthKitWriteStatus = .saved
                meal.healthKitSampleIds = sampleIds
                await refreshNutritionWriteAuthorizationStatus()
                healthWritebackMessage = appleHealthWritebackSuccessMessage
            } catch {
                meal.healthKitWriteStatus = .failed
                meal.healthKitSampleIds = []
                healthWritebackError = error
                await refreshNutritionWriteAuthorizationStatus()
            }
        }

        try await saveMeal(meal)
        await saveMealDetailTemplateIfNeeded(meal: meal, details: mealDetails)

        if let healthWritebackError {
            let message = healthWritebackError.localizedDescription
            mealSyncStatus = "Meal saved. Apple Health write failed."
            return MealSaveResult(didSaveToAppleHealth: false, appleHealthMessage: message)
        }

        if writeToAppleHealth {
            Task { await refreshHealthSnapshot() }
        }

        return MealSaveResult(
            didSaveToAppleHealth: writeToAppleHealth,
            appleHealthMessage: healthWritebackMessage
        )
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

            let fileURL = localMealPhotoURL(in: directory, mealId: mealId)
            try imageData.write(to: fileURL, options: [.atomic])
            return fileURL.path
        } catch {
            mealSyncStatus = "Meal photo could not be saved locally"
            return nil
        }
    }

    private func existingLocalMealPhotoPath(mealId: UUID) -> String? {
        guard
            let directory = try? FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: false
            )
            .appendingPathComponent("MealPhotos", isDirectory: true)
        else {
            return nil
        }

        let fileURL = localMealPhotoURL(in: directory, mealId: mealId)
        return FileManager.default.fileExists(atPath: fileURL.path) ? fileURL.path : nil
    }

    private func localMealPhotoURL(in directory: URL, mealId: UUID) -> URL {
        directory.appendingPathComponent("\(mealId.uuidString).jpg")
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
            fiberG: 0,
            sugarG: 0,
            saturatedFatG: 0,
            sodiumMg: 0,
            confidence: 0,
            assumptions: ["AI meal estimates are off for testing."]
        )
    }

    private func uploadMealPhoto(_ imageData: Data, mealId: UUID, userId: UUID, capturedAt: Date) async throws -> String {
        let storage = try mealPhotoStorageFactory()
        return try await storage.uploadMealPhoto(imageData, mealId: mealId, userId: userId, capturedAt: capturedAt)
    }

    private func saveMealDetailTemplateIfNeeded(meal: MealRecord, details: String) async {
        guard let authenticatedUser, userSettings?.syncEnabled != false else {
            return
        }

        let trimmedDetails = details.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedDetails.isEmpty else {
            return
        }

        let title = MealDetailTemplate.title(
            for: meal.finalUserEditedValues.mealName,
            details: trimmedDetails
        )

        do {
            let sync = try mealDetailTemplateSyncFactory()
            let template = try await sync.upsertTemplate(
                title: title,
                details: trimmedDetails,
                sourceMealRecordId: meal.id,
                for: authenticatedUser.id
            )
            mergeMealDetailTemplate(template)
        } catch {
            mealSyncStatus = "Meal saved. Suggestions will finish syncing later."
        }
    }

    private func mergeMealDetailTemplate(_ template: MealDetailTemplate) {
        mealDetailTemplates.removeAll { $0.id == template.id || $0.normalizedTitle == template.normalizedTitle }
        mealDetailTemplates.insert(template, at: 0)
        mealDetailTemplates = mealDetailTemplates
            .sorted {
                if $0.lastUsedAt != $1.lastUsedAt {
                    return $0.lastUsedAt > $1.lastUsedAt
                }
                return $0.useCount > $1.useCount
            }
            .prefix(24)
            .map { $0 }
    }

    private func hydrateMealPhotos(_ meals: [MealRecord]) async -> [MealRecord] {
        var hydrated = meals.map { meal in
            var meal = meal
            if meal.localPhotoPath == nil {
                meal.localPhotoPath = existingLocalMealPhotoPath(mealId: meal.id)
            }
            return meal
        }

        guard let storage = try? mealPhotoStorageFactory() else {
            return hydrated
        }

        for index in hydrated.indices {
            var meal = hydrated[index]
            if shouldHydrateMealPhoto(meal), let storagePath = meal.photoStoragePath {
                do {
                    let data = try await storage.downloadMealPhoto(storagePath: storagePath)
                    meal.localPhotoPath = saveLocalMealPhoto(data, mealId: meal.id)
                } catch {
                    mealSyncStatus = "Meal photos will finish syncing later"
                }
            }
            hydrated[index] = meal
        }
        return hydrated
    }

    private func shouldHydrateMealPhoto(_ meal: MealRecord) -> Bool {
        guard meal.photoStoragePath != nil else {
            return false
        }

        guard let localPhotoPath = meal.localPhotoPath else {
            return true
        }

        return !FileManager.default.fileExists(atPath: localPhotoPath)
    }

    private func syncMealAIContextIfNeeded() async {
        guard let authenticatedUser, userSettings?.syncEnabled != false else {
            return
        }

        do {
            let context = MealAIContext(meals: mealRecords)
            try await aiContextSyncFactory().updateRecentMealSummary(context.summary, for: authenticatedUser.id)
        } catch {
            mealSyncStatus = "Meal context will finish syncing later"
        }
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
            await refreshCoachMemory()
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
        workoutLog = nil
        workoutCoachResultStatus = "Workout ready"
        workoutLogStatus = "Workout log ready"
        await refreshCoachMemory()
    }

    func refreshDietCoachResult() async {
        guard let authenticatedUser else {
            return
        }

        do {
            dietCoachResultStatus = "Loading Diet Coach"
            await refreshCoachMemory()
            let service = try coachingResultFactory()
            dietCoachResult = try await service.generateDietResult(
                userId: authenticatedUser.id,
                profile: profile,
                healthSnapshot: healthSnapshot,
                meals: mealRecords,
                latestCheckIn: latestCheckIn,
                coachMemory: coachMemorySummary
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
            let memory = await fetchWorkoutMemorySummary(for: authenticatedUser.id)
            await refreshCoachMemory(workoutMemory: memory)
            workoutCoachResult = try await service.generateWorkoutResult(
                userId: authenticatedUser.id,
                profile: profile,
                healthSnapshot: healthSnapshot,
                latestCheckIn: latestCheckIn,
                workoutMemory: memory,
                coachMemory: coachMemorySummary
            )
            workoutCoachResultStatus = workoutCoachResult?.model == "local-rules-v1" ? "Local workout ready" : "AI workout ready"
            await refreshWorkoutLog()
        } catch {
            workoutCoachResultStatus = error.localizedDescription
        }
    }

    func refreshWorkoutLog() async {
        guard let workoutResultId = workoutCoachResult?.id else {
            workoutLog = nil
            workoutLogStatus = "No workout log yet"
            return
        }

        do {
            workoutLogStatus = "Loading workout log"
            let sync = try workoutLogSyncFactory()
            workoutLog = try await sync.fetchWorkoutLog(for: workoutResultId)
            workoutLogStatus = workoutLog == nil ? "No workout log yet" : "Workout log saved"
        } catch {
            workoutLogStatus = error.localizedDescription
        }
    }

    func saveWorkoutLog(_ log: WorkoutLog) async throws {
        let sync = try workoutLogSyncFactory()
        try await sync.saveWorkoutLog(log)
        workoutLog = log
        workoutMemorySummary = await fetchWorkoutMemorySummary(for: log.userId)
        await refreshCoachMemory(workoutMemory: workoutMemorySummary)
        workoutLogStatus = "Workout log saved"
    }

    func refreshCoachMemory(workoutMemory: WorkoutMemorySummary? = nil) async {
        guard let authenticatedUser else {
            coachMemorySummary = .empty
            return
        }

        let effectiveWorkoutMemory = workoutMemory ?? workoutMemorySummary
        let memory = CoachMemorySummary.make(
            meals: mealRecords,
            healthSnapshot: healthSnapshot,
            healthTrends: healthTrends,
            latestCheckIn: latestCheckIn,
            workoutMemory: effectiveWorkoutMemory
        )
        coachMemorySummary = memory

        guard userSettings?.syncEnabled != false else {
            return
        }

        do {
            try await coachMemorySyncFactory().upsertMemory(memory, for: authenticatedUser.id)
        } catch {
            coachSyncStatus = "Coach memory will finish syncing later"
        }
    }

    private func fetchWorkoutMemorySummary(for userId: UUID) async -> WorkoutMemorySummary {
        do {
            let sync = try workoutLogSyncFactory()
            let entries = try await sync.fetchRecentWorkoutMemory(for: userId, limit: 7)
            let summary = WorkoutMemorySummary(entries: entries)
            workoutMemorySummary = summary
            return summary
        } catch {
            workoutLogStatus = "Workout memory unavailable"
            workoutMemorySummary = .empty
            return .empty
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

        let previousCoachSyncStatus = coachSyncStatus

        do {
            coachSyncStatus = "Loading daily coaching"
            let coachService = try coachServiceFactory()
            let trendContext = try? await healthService.fetchRecentTrends(days: 7)
            await refreshCoachMemory()
            let generation = try await coachService.generateDailyCards(
                profile: profile,
                snapshot: healthSnapshot,
                trends: trendContext,
                coachMemory: coachMemorySummary
            )
            coachCards = generation.cards
            coachSyncStatus = "Daily coaching updated"
        } catch {
            coachSyncStatus = Self.isCancellation(error) ? previousCoachSyncStatus : error.localizedDescription
        }
    }

    func signOut() async {
        do {
            let authService = try authServiceFactory()
            try await authService.signOut()
        } catch {
            settingsSyncStatus = error.localizedDescription
        }

        hasCompletedOnboarding = false
        isRestoringSession = false
        authenticatedUser = nil
        profile = .empty
        userSettings = nil
        mealRecords = []
        latestCheckIn = nil
        dietCoachResult = nil
        workoutCoachResult = nil
        workoutLog = nil
        workoutMemorySummary = .empty
        coachMemorySummary = .empty
        workoutLogStatus = "Workout log ready"
        coachCards = CoachCard.placeholderCards
        healthSnapshot = .placeholder
        healthTrends = .placeholder
        healthDataState = .sample
    }
}

private extension AppState {
    static func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError {
            return true
        }

        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
    }
}

private extension UserProfile {
    func hasDifferentWorkoutPreferences(than other: UserProfile) -> Bool {
        workoutLocation != other.workoutLocation ||
            trainingExperience != other.trainingExperience ||
            currentFitnessLevel != other.currentFitnessLevel ||
            preferredWorkoutDurationMinutes != other.preferredWorkoutDurationMinutes ||
            weeklyWorkoutTarget != other.weeklyWorkoutTarget ||
            availableEquipment != other.availableEquipment ||
            preferredFocusAreas != other.preferredFocusAreas ||
            preferredExercises != other.preferredExercises ||
            dislikedExercises != other.dislikedExercises ||
            workoutLimitationsNote != other.workoutLimitationsNote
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
