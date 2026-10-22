import Foundation

@MainActor
final class AppState: ObservableObject {
    @Published var hasCompletedOnboarding = false
    @Published var isRestoringSession = true
    @Published var authenticatedUser: AuthenticatedUser?
    @Published var profile = UserProfile.empty
    @Published var healthSnapshot = HealthSnapshot.empty(at: .now)
    @Published var healthTrends = HealthTrendSummary.empty
    @Published var healthDataState = HealthDataState.sample
    @Published var healthNutritionWriteStatus = HealthNutritionWriteAuthorizationStatus.deniedOrMissing(missing: [])
    @Published var userSettings: UserSettings?
    @Published var settingsSyncStatus = "Settings ready"
    @Published var coachSyncStatus = "Daily coaching ready"
    @Published var coachCards: [CoachCard] = []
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

    @Published var recentMealRecords: [MealRecord] = []
    @Published var recentWorkoutEntries: [WorkoutMemoryEntry] = []
    @Published var progressStatus = "Your last seven days"
    @Published var isRecoveringPassword = false
    @Published var recoveryMessage: String?
    @Published private(set) var pendingMealOperationCount = 0
    @Published private(set) var pendingDeletionCount = 0

    private struct SessionStamp: Equatable {
        var generation: Int
        var userID: UUID?
    }
    private var sessionGeneration = 0
    private var preferenceRevision = 0
    private var isFlushingPreferences = false
    private var currentSession: SessionStamp { SessionStamp(generation: sessionGeneration, userID: authenticatedUser?.id) }
    private func isCurrent(_ session: SessionStamp) -> Bool { currentSession == session }

    private let localMealStore: LocalMealStoring
    private let accountCache: LocalAccountCache
    private var storedMeals: [StoredMeal] = []
    private var mealStoreUserID: UUID?
    private var syncingMealIDs: Set<UUID> = []
    private var isRefreshingMealStore = false
    private var mealStoreLoadError: Error?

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
        localMealStore: LocalMealStoring = LocalMealStore(),
        accountCache: LocalAccountCache = LocalAccountCache(),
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
        self.localMealStore = localMealStore
        self.accountCache = accountCache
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
        var session = currentSession
        defer { if isCurrent(session) { isRestoringSession = false } }
        do {
            let authService = try authServiceFactory()
            let restoredUser = await authService.restoreSessionUser()
            guard isCurrent(session), let user = restoredUser ?? authService.currentUser else { return }
            if let cached = accountCache.load(for: user.id) {
                completeOnboarding(with: cached.profile, user: user)
                session = currentSession
            }
            do {
                guard var restoredProfile = try await profileSyncFactory().fetchProfile(for: user.id), isCurrent(session) else { return }
                let notes = try await importantNotesSyncFactory().fetchActiveNotes(for: user.id)
                guard isCurrent(session) else { return }
                restoredProfile.importantNotes = notes
                completeOnboarding(with: restoredProfile, user: user)
                session = currentSession
                await refreshSettings()
            } catch {
                guard isCurrent(session) else { return }
                settingsSyncStatus = hasCompletedOnboarding ? "Using saved preferences on this device" : error.localizedDescription
            }
        } catch {
            guard isCurrent(session) else { return }
            settingsSyncStatus = error.localizedDescription
        }
    }

    func completeOnboarding(with profile: UserProfile, user: AuthenticatedUser) {
        if authenticatedUser?.id != user.id { resetAccountState() }
        authenticatedUser = user
        let cached = accountCache.load(for: user.id)
        self.profile = cached?.pendingPreferencesSync == true ? cached!.profile : profile
        userSettings = cached?.settings ?? UserSettings.defaults(for: user.id, goal: self.profile.targetBodyDirection)
        hasCompletedOnboarding = true
        try? accountCache.save(profile: self.profile, settings: userSettings, pendingSync: cached?.pendingPreferencesSync == true)
        loadLocalMeals(for: user.id)
    }

    func refreshSettings() async {
        guard let userID = authenticatedUser?.id else { return }
        let session = currentSession
        if accountCache.load(for: userID)?.pendingPreferencesSync == true {
            await flushPreferences(for: session)
            guard isCurrent(session) else { return }
            if accountCache.load(for: userID)?.pendingPreferencesSync == true { return }
        }
        let revision = preferenceRevision
        do {
            settingsSyncStatus = "Loading settings"
            let sync = try userSettingsSyncFactory()
            let fetched = try await sync.fetchSettings(for: userID)
            guard isCurrent(session), preferenceRevision == revision else { return }
            if var settings = fetched {
                settings.goal = profile.targetBodyDirection
                userSettings = settings
            } else {
                let defaults = userSettings ?? UserSettings.defaults(for: userID, goal: profile.targetBodyDirection)
                try await sync.saveSettings(defaults)
                guard isCurrent(session), preferenceRevision == revision else { return }
                userSettings = defaults
            }
            try accountCache.save(profile: profile, settings: userSettings)
            settingsSyncStatus = "Settings updated"
        } catch {
            guard isCurrent(session), preferenceRevision == revision else { return }
            settingsSyncStatus = "Using saved settings · refresh when connected"
        }
    }

    func saveSettings(_ settings: UserSettings) async throws {
        guard authenticatedUser?.id == settings.userId else { throw MealOperationError.signInRequired }
        let session = currentSession
        let didChangeGoal = profile.targetBodyDirection != settings.goal
        var updatedProfile = profile
        updatedProfile.targetBodyDirection = settings.goal
        updatedProfile.updatedAt = .now
        var updatedSettings = settings
        updatedSettings.updatedAt = .now
        try accountCache.save(profile: updatedProfile, settings: updatedSettings, pendingSync: true)
        preferenceRevision += 1
        userSettings = updatedSettings
        profile = updatedProfile
        publishLocalMeals()
        if didChangeGoal { invalidateCoaching() }
        await flushPreferences(for: session)
        guard isCurrent(session) else { return }
        if settings.syncEnabled { await retryPendingMeals(includeHealth: false) }
    }

    func saveProfilePreferences(_ updatedProfile: UserProfile) async throws {
        guard authenticatedUser?.id == updatedProfile.id else { throw MealOperationError.signInRequired }
        let session = currentSession
        var updatedSettings = userSettings
        updatedSettings?.goal = updatedProfile.targetBodyDirection
        try accountCache.save(profile: updatedProfile, settings: updatedSettings, pendingSync: true)
        preferenceRevision += 1
        profile = updatedProfile
        userSettings = updatedSettings
        invalidateCoaching()
        await flushPreferences(for: session)
    }

    private func flushPreferences(for session: SessionStamp) async {
        guard isCurrent(session), let userID = session.userID, !isFlushingPreferences else { return }
        isFlushingPreferences = true
        defer { if isCurrent(session) { isFlushingPreferences = false } }
        while isCurrent(session) {
            let revision = preferenceRevision
            let pendingProfile = profile
            let pendingSettings = userSettings
            do {
                if let pendingSettings { try await userSettingsSyncFactory().saveSettings(pendingSettings) }
                guard isCurrent(session) else { return }
                if preferenceRevision != revision { continue }
                try await profileSyncFactory().upsertProfile(pendingProfile)
                guard isCurrent(session) else { return }
                if preferenceRevision != revision { continue }
                try await importantNotesSyncFactory().replaceActiveNotes(pendingProfile.importantNotes, for: userID)
                guard isCurrent(session) else { return }
                if preferenceRevision != revision { continue }
                try await aiContextSyncFactory().upsertContext(for: pendingProfile)
                guard isCurrent(session) else { return }
                if preferenceRevision != revision { continue }
                try accountCache.save(profile: pendingProfile, settings: pendingSettings)
                settingsSyncStatus = "Preferences saved"
                return
            } catch {
                guard isCurrent(session) else { return }
                settingsSyncStatus = "Saved on this device · preferences will sync when connected"
                return
            }
        }
    }

    private func invalidateCoaching() {
        dietCoachResult = nil
        workoutCoachResult = nil
        workoutLog = nil
        coachCards = []
        dietCoachResultStatus = "Diet Coach ready"
        workoutCoachResultStatus = "Workout ready"
        workoutLogStatus = "Workout log ready"
    }

    func refreshHealthSnapshot() async {
        let session = currentSession
        await refreshNutritionWriteAuthorizationStatus()
        guard isCurrent(session) else { return }
        do {
            healthDataState = .refreshing
            try await healthService.requestReadAuthorizationIfNeeded()
            guard isCurrent(session) else { return }
            let snapshot = try await healthService.fetchTodaySnapshot()
            guard isCurrent(session) else { return }
            let trends = try await healthService.fetchRecentTrends(days: 30)
            guard isCurrent(session) else { return }
            healthSnapshot = snapshot
            healthTrends = trends
            healthDataState = .appleHealth
            await refreshNutritionWriteAuthorizationStatus()
        } catch {
            guard isCurrent(session) else { return }
            healthDataState = .unavailable(error.localizedDescription)
            healthTrends = .empty
            await refreshNutritionWriteAuthorizationStatus()
        }
    }

    func requestNutritionWriteAuthorization() async {
        let session = currentSession
        do {
            try await healthService.requestNutritionWriteAuthorization()
            guard isCurrent(session) else { return }
            await refreshNutritionWriteAuthorizationStatus()
        } catch {
            guard isCurrent(session) else { return }
            healthNutritionWriteStatus = .unavailable(error.localizedDescription)
        }
    }

    func refreshNutritionWriteAuthorizationStatus() async {
        let session = currentSession
        let status = await healthService.nutritionWriteAuthorizationStatus()
        guard isCurrent(session) else { return }
        healthNutritionWriteStatus = status
    }

    func refreshMeals() async {
        let session = currentSession
        _ = await loadMealJournal(on: .now)
        guard isCurrent(session) else { return }
        await syncMealAIContextIfNeeded()
        guard isCurrent(session) else { return }
        await refreshCoachMemory()
    }

    func refreshMealDetailTemplates() async {
        let session = currentSession
        guard let authenticatedUser else {
            return
        }

        guard userSettings?.syncEnabled != false else {
            mealDetailTemplates = []
            return
        }

        do {
            let sync = try mealDetailTemplateSyncFactory()
            let templates = try await sync.fetchTemplates(for: authenticatedUser.id, limit: 24)
            guard isCurrent(session) else { return }
            mealDetailTemplates = templates
        } catch {
            guard isCurrent(session) else { return }
            mealDetailTemplates = []
        }
    }

    func saveMeal(_ meal: MealRecord) async throws {
        guard let userID = authenticatedUser?.id else { throw MealOperationError.signInRequired }
        try ensureLocalMeals(for: userID)
        guard !syncingMealIDs.contains(meal.id) else { throw MealOperationError.operationInProgress }
        try persist(StoredMeal(meal: meal), for: userID)
        await synchronizeMeal(meal.id, for: userID, includeHealth: false)
    }

    func estimateReviewedMeal(imageData: Data, details: String) async throws -> MealEstimateResult {
        try await mealEstimate(for: imageData, details: details)
    }

    func saveReviewedMeal(
        imageData: Data?,
        estimate: MealEstimateResult,
        reviewedValues: MealEstimateResult,
        mealDetails: String,
        mealID: UUID = UUID(),
        capturedAt: Date = .now,
        writeToHealth: Bool = true
    ) async throws -> MealSaveResult {
        let session = currentSession
        guard let userID = authenticatedUser?.id else { throw MealOperationError.signInRequired }
        guard reviewedValues.hasValidNutrition else { throw MealValidationError.invalidNutrition }
        try ensureLocalMeals(for: userID)
        guard !syncingMealIDs.contains(mealID) else { throw MealOperationError.operationInProgress }
        if storedMeals.contains(where: { $0.id == mealID }) {
            await synchronizeMeal(mealID, for: userID, includeHealth: writeToHealth)
        } else {
            let photoPath = imageData.flatMap { saveLocalMealPhoto($0, mealId: mealID) }
            let meal = MealRecord(id: mealID, capturedAt: capturedAt, localPhotoPath: photoPath,
                photoStoragePath: nil, rawEstimate: estimate, finalUserEditedValues: reviewedValues,
                healthKitWriteStatus: .notRequested, healthKitSampleIds: [])
            var entry = StoredMeal(meal: meal, needsPhotoUpload: photoPath != nil, needsHealthSync: writeToHealth)
            entry.meal.healthSyncVersion = entry.revision
            entry.healthWriteRequested = writeToHealth
            // The durable record precedes every external side effect.
            try persist(entry, for: userID)
            await synchronizeMeal(mealID, for: userID, includeHealth: writeToHealth)
        }
        guard isCurrent(session),
              let entry = storedMeals.first(where: { $0.id == mealID }) else { throw MealOperationError.signInRequired }
        await saveMealDetailTemplateIfNeeded(meal: entry.meal, details: mealDetails)
        guard isCurrent(session) else { throw MealOperationError.signInRequired }
        await syncMealAIContextIfNeeded()
        guard isCurrent(session) else { throw MealOperationError.signInRequired }
        await refreshCoachMemory()
        guard isCurrent(session) else { throw MealOperationError.signInRequired }
        if writeToHealth { await refreshHealthSnapshot() }
        guard isCurrent(session) else { throw MealOperationError.signInRequired }
        return MealSaveResult(didSaveToAppleHealth: entry.meal.healthKitWriteStatus == .saved,
            appleHealthMessage: entry.healthMessage)
    }

    private func saveLocalMealPhoto(_ imageData: Data, mealId: UUID, for userID: UUID? = nil) -> String? {
        do {
            let directory = try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            .appendingPathComponent("MealPhotos", isDirectory: true)
            .appendingPathComponent((userID ?? authenticatedUser?.id)?.uuidString ?? "signed-out", isDirectory: true)

            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

            let fileURL = localMealPhotoURL(in: directory, mealId: mealId)
            try imageData.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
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
            .appendingPathComponent(authenticatedUser?.id.uuidString ?? "signed-out", isDirectory: true)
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
        let session = currentSession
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
            guard isCurrent(session) else { return }
            mergeMealDetailTemplate(template)
        } catch {
            guard isCurrent(session) else { return }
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
        let userID = authenticatedUser?.id
        let session = currentSession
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
                    guard isCurrent(session) else { return hydrated }
                    meal.localPhotoPath = saveLocalMealPhoto(data, mealId: meal.id, for: userID)
                } catch {
                    guard isCurrent(session) else { return hydrated }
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
        let session = currentSession
        guard let authenticatedUser, userSettings?.syncEnabled != false else {
            return
        }

        do {
            let context = MealAIContext(meals: mealRecords)
            try await aiContextSyncFactory().updateRecentMealSummary(context.summary, for: authenticatedUser.id)
        } catch {
            guard isCurrent(session) else { return }
            mealSyncStatus = "Meal context will finish syncing later"
        }
    }

    var todayMealTotals: DietaryTotals { mealRecords.dietaryTotals }
    var nutritionTotalsSource: String { "Meals saved in Velora today" }

    var hasSavedMealsToday: Bool {
        !mealRecords.isEmpty
    }

    func refreshLatestCheckIn() async {
        guard let userID = authenticatedUser?.id else { return }
        let session = currentSession
        do {
            checkInSyncStatus = "Loading workout context"
            let checkIn = try await checkInSyncFactory().fetchLatestCheckIn(for: userID)
            guard isCurrent(session) else { return }
            latestCheckIn = checkIn
            await refreshCoachMemory()
            guard isCurrent(session) else { return }
            checkInSyncStatus = latestCheckIn == nil ? "No workout context yet" : "Workout context updated"
        } catch {
            guard isCurrent(session) else { return }
            checkInSyncStatus = error.localizedDescription
        }
    }

    func saveCheckIn(_ checkIn: CheckIn) async throws {
        guard authenticatedUser?.id == checkIn.userId else { throw MealOperationError.signInRequired }
        let session = currentSession
        try await checkInSyncFactory().saveCheckIn(checkIn)
        guard isCurrent(session) else { throw MealOperationError.signInRequired }
        latestCheckIn = checkIn
        checkInSyncStatus = "Workout context saved"
        workoutCoachResult = nil
        workoutLog = nil
        workoutCoachResultStatus = "Workout ready"
        workoutLogStatus = "Workout log ready"
        await refreshCoachMemory()
    }

    func refreshDietCoachResult() async {
        guard let userID = authenticatedUser?.id else { return }
        let session = currentSession
        do {
            dietCoachResultStatus = "Loading Diet Coach"
            await refreshCoachMemory()
            guard isCurrent(session) else { return }
            let result = try await coachingResultFactory().generateDietResult(
                userId: userID, profile: profile, healthSnapshot: healthSnapshot, meals: mealRecords,
                latestCheckIn: latestCheckIn, coachMemory: coachMemorySummary)
            guard isCurrent(session) else { return }
            dietCoachResult = result
            dietCoachResultStatus = result.model == "local-rules-v1" ? "Local guidance ready" : "AI guidance ready"
        } catch {
            guard isCurrent(session) else { return }
            dietCoachResultStatus = error.localizedDescription
        }
    }

    func refreshWorkoutCoachResult() async {
        guard let userID = authenticatedUser?.id, let checkIn = latestCheckIn else { return }
        let session = currentSession
        do {
            workoutCoachResultStatus = "Loading workout"
            let memory = await fetchWorkoutMemorySummary(for: userID)
            guard isCurrent(session) else { return }
            await refreshCoachMemory(workoutMemory: memory)
            guard isCurrent(session) else { return }
            let result = try await coachingResultFactory().generateWorkoutResult(
                userId: userID, profile: profile, healthSnapshot: healthSnapshot, latestCheckIn: checkIn,
                workoutMemory: memory, coachMemory: coachMemorySummary)
            guard isCurrent(session), latestCheckIn?.id == checkIn.id else { return }
            workoutCoachResult = result
            workoutCoachResultStatus = result.model == "local-rules-v1" ? "Local workout ready" : "AI workout ready"
            await refreshWorkoutLog()
        } catch {
            guard isCurrent(session) else { return }
            workoutCoachResultStatus = error.localizedDescription
        }
    }

    func refreshWorkoutLog() async {
        guard let workoutResultID = workoutCoachResult?.id else {
            workoutLog = nil; workoutLogStatus = "No workout log yet"; return
        }
        let session = currentSession
        do {
            workoutLogStatus = "Loading workout log"
            let log = try await workoutLogSyncFactory().fetchWorkoutLog(for: workoutResultID)
            guard isCurrent(session), workoutCoachResult?.id == workoutResultID else { return }
            workoutLog = log
            workoutLogStatus = log == nil ? "No workout log yet" : "Workout log saved"
        } catch {
            guard isCurrent(session), workoutCoachResult?.id == workoutResultID else { return }
            workoutLogStatus = error.localizedDescription
        }
    }

    func saveWorkoutLog(_ log: WorkoutLog) async throws {
        guard authenticatedUser?.id == log.userId else { throw MealOperationError.signInRequired }
        let session = currentSession
        try await workoutLogSyncFactory().saveWorkoutLog(log)
        guard isCurrent(session) else { throw MealOperationError.signInRequired }
        if workoutCoachResult?.id == log.workoutResultId { workoutLog = log }
        let memory = await fetchWorkoutMemorySummary(for: log.userId)
        guard isCurrent(session) else { return }
        workoutMemorySummary = memory
        await refreshCoachMemory(workoutMemory: memory)
        guard isCurrent(session) else { return }
        workoutLogStatus = "Workout log saved"
    }

    func refreshCoachMemory(workoutMemory: WorkoutMemorySummary? = nil) async {
        guard let userID = authenticatedUser?.id else { return }
        let session = currentSession
        let memory = CoachMemorySummary.make(meals: mealRecords, healthSnapshot: healthSnapshot,
            healthTrends: healthTrends, latestCheckIn: latestCheckIn, workoutMemory: workoutMemory ?? workoutMemorySummary)
        coachMemorySummary = memory
        guard userSettings?.syncEnabled != false else { return }
        do { try await coachMemorySyncFactory().upsertMemory(memory, for: userID) }
        catch {
            guard isCurrent(session) else { return }
            coachSyncStatus = "Coach memory will finish syncing later"
        }
    }

    private func fetchWorkoutMemorySummary(for userID: UUID) async -> WorkoutMemorySummary {
        let session = currentSession
        do {
            let entries = try await workoutLogSyncFactory().fetchRecentWorkoutMemory(for: userID, limit: 7)
            guard isCurrent(session) else { return .empty }
            let summary = WorkoutMemorySummary(entries: entries)
            workoutMemorySummary = summary
            return summary
        } catch {
            guard isCurrent(session) else { return .empty }
            workoutLogStatus = "Workout memory unavailable"
            workoutMemorySummary = .empty
            return .empty
        }
    }

    func refreshDailyCoach() async {
        guard authenticatedUser != nil else { return }
        let session = currentSession
        let previousStatus = coachSyncStatus
        do {
            coachSyncStatus = "Loading daily coaching"
            let trends = try? await healthService.fetchRecentTrends(days: 7)
            guard isCurrent(session) else { return }
            await refreshCoachMemory()
            guard isCurrent(session) else { return }
            let generation = try await coachServiceFactory().generateDailyCards(
                profile: profile, snapshot: healthSnapshot, trends: trends, coachMemory: coachMemorySummary)
            guard isCurrent(session) else { return }
            coachCards = generation.cards
            coachSyncStatus = generation.model == "local-rules-v1" ? "Local guidance ready" : "Daily guidance updated"
        } catch {
            guard isCurrent(session) else { return }
            coachSyncStatus = Self.isCancellation(error) ? previousStatus : error.localizedDescription
        }
    }

    func signOut() async {
        let service = try? authServiceFactory()
        resetAccountState()
        isRestoringSession = true
        let session = currentSession
        defer { if isCurrent(session) { isRestoringSession = false } }
        do { try await service?.signOut() }
        catch {
            guard isCurrent(session) else { return }
            settingsSyncStatus = "Signed out on this device"
        }
    }

    private func resetAccountState() {
        sessionGeneration += 1
        preferenceRevision = 0
        isFlushingPreferences = false
        isRefreshingMealStore = false
        hasCompletedOnboarding = false
        isRestoringSession = false
        authenticatedUser = nil
        profile = .empty
        userSettings = nil
        mealRecords = []
        mealDetailTemplates = []
        recentMealRecords = []
        recentWorkoutEntries = []
        storedMeals = []
        mealStoreUserID = nil
        mealStoreLoadError = nil
        pendingMealOperationCount = 0
        pendingDeletionCount = 0
        isRecoveringPassword = false
        recoveryMessage = nil
        latestCheckIn = nil
        dietCoachResult = nil
        workoutCoachResult = nil
        workoutLog = nil
        workoutMemorySummary = .empty
        coachMemorySummary = .empty
        settingsSyncStatus = "Settings ready"
        coachSyncStatus = "Daily coaching ready"
        mealSyncStatus = "Meals ready"
        checkInSyncStatus = "Workout context ready"
        dietCoachResultStatus = "Diet Coach ready"
        workoutCoachResultStatus = "Workout ready"
        workoutLogStatus = "Workout log ready"
        progressStatus = "Your last seven days"
        coachCards = []
        healthSnapshot = .empty(at: .now)
        healthTrends = .empty
        healthDataState = .sample
        healthNutritionWriteStatus = .deniedOrMissing(missing: [])
    }
}

extension AppState {
    func handleRecoveryURL(_ url: URL) async {
        guard url.scheme == "app.velora.ios", url.host == "auth", url.path == "/recovery" else { return }
        resetAccountState()
        isRestoringSession = true
        let session = currentSession
        do {
            let user = try await authServiceFactory().handleRecoveryCallback(url)
            guard isCurrent(session) else { return }
            authenticatedUser = user
            isRestoringSession = false
            isRecoveringPassword = true
            recoveryMessage = nil
        } catch {
            guard isCurrent(session) else { return }
            isRestoringSession = false
            recoveryMessage = "This recovery link could not be verified. Request a new link and try again."
        }
    }

    func finishPasswordRecovery(_ password: String) async throws {
        guard isRecoveringPassword else { throw MealOperationError.signInRequired }
        let session = currentSession
        try await authServiceFactory().updatePassword(password)
        guard isCurrent(session) else { throw MealOperationError.signInRequired }
        isRecoveringPassword = false
        recoveryMessage = "Password updated."
        await restoreSessionIfAvailable()
    }

    func loadMealJournal(on date: Date) async -> [MealRecord] {
        let session = currentSession
        guard let userID = authenticatedUser?.id else { return [] }
        do { try ensureLocalMeals(for: userID) }
        catch { mealSyncStatus = "Saved meals could not be opened: \(error.localizedDescription)"; return [] }
        guard userSettings?.syncEnabled != false else {
            mealSyncStatus = "Meals saved on this device"
            publishLocalMeals()
            return journalMeals(on: date)
        }
        guard !isRefreshingMealStore else { return journalMeals(on: date) }
        isRefreshingMealStore = true
        defer { if isCurrent(session) { isRefreshingMealStore = false } }
        await retryPendingMeals(includeHealth: false)
        guard isCurrent(session) else { return [] }
        let startedAt = Date()
        do {
            let meals = try await mealRecordSyncFactory().fetchMeals(for: userID, on: date)
            guard isCurrent(session) else { return [] }
            try mergeRemoteMeals(meals, from: Calendar.current.startOfDay(for: date),
                to: Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: date)) ?? date,
                fetchedAt: startedAt, for: userID)
            let hydrated = await hydrateMealPhotos(journalMeals(on: date))
            guard isCurrent(session) else { return [] }
            for meal in hydrated {
                if var local = storedMeals.first(where: { $0.id == meal.id }), !local.isDeleted {
                    local.meal.localPhotoPath = meal.localPhotoPath
                    try persist(local, for: userID)
                }
            }
            mealSyncStatus = pendingMealOperationCount > 0 ? "Saved here · some changes are waiting to sync" : "Meals up to date"
        } catch {
            guard isCurrent(session) else { return [] }
            mealSyncStatus = "Using saved meals · retry when connected"
        }
        return journalMeals(on: date)
    }

    func journalMeals(on date: Date) -> [MealRecord] {
        storedMeals.filter { !$0.isDeleted && Calendar.current.isDate($0.meal.capturedAt, inSameDayAs: date) }
            .map(\.meal).sorted { $0.capturedAt > $1.capturedAt }
    }

    func wantsHealthWrite(for id: UUID) -> Bool {
        guard let entry = storedMeals.first(where: { $0.id == id }) else { return false }
        return entry.healthWriteRequested ?? (entry.needsHealthSync || entry.meal.healthKitWriteStatus == .saved || !entry.meal.healthKitSampleIds.isEmpty)
    }

    func mealStatus(for id: UUID) -> String {
        guard let entry = storedMeals.first(where: { $0.id == id }) else { return "Saved meal" }
        let location = userSettings?.syncEnabled == false ? "Saved on this device" : entry.needsCloudSync ? "Saved here · sync pending" : "Synced"
        return [location, entry.healthMessage].compactMap { $0 }.joined(separator: " · ")
    }

    func updateMeal(_ meal: MealRecord, writeToHealth: Bool) async throws {
        let session = currentSession
        guard let userID = authenticatedUser?.id else { throw MealOperationError.signInRequired }
        guard meal.finalUserEditedValues.hasValidNutrition else { throw MealValidationError.invalidNutrition }
        try ensureLocalMeals(for: userID)
        guard !syncingMealIDs.contains(meal.id) else { throw MealOperationError.operationInProgress }
        guard var entry = storedMeals.first(where: { $0.id == meal.id && !$0.isDeleted }) else { throw MealOperationError.mealNotFound }
        let hadHealthWrite = entry.meal.healthKitWriteStatus == .saved || !entry.meal.healthKitSampleIds.isEmpty
        entry.meal = meal
        entry.revision = max(entry.revision + 1, Int(Date().timeIntervalSince1970 * 1_000))
        entry.meal.healthSyncVersion = entry.revision
        entry.needsCloudSync = true
        entry.needsHealthSync = writeToHealth || hadHealthWrite
        entry.healthWriteRequested = writeToHealth || hadHealthWrite
        entry.updatedAt = .now
        entry.healthMessage = entry.needsHealthSync ? "Apple Health update pending" : nil
        try persist(entry, for: userID)
        await synchronizeMeal(meal.id, for: userID, includeHealth: true)
        guard isCurrent(session) else { throw MealOperationError.signInRequired }
        await syncMealAIContextIfNeeded()
        guard isCurrent(session) else { throw MealOperationError.signInRequired }
        await refreshHealthSnapshot()
    }

    func deleteMeal(_ meal: MealRecord) async throws {
        let session = currentSession
        guard let userID = authenticatedUser?.id else { throw MealOperationError.signInRequired }
        try ensureLocalMeals(for: userID)
        guard !syncingMealIDs.contains(meal.id) else { throw MealOperationError.operationInProgress }
        guard var entry = storedMeals.first(where: { $0.id == meal.id }) else { throw MealOperationError.mealNotFound }
        entry.isDeleted = true
        entry.needsCloudSync = true
        entry.needsPhotoUpload = false
        entry.needsPhotoDeletion = entry.meal.photoStoragePath != nil
        entry.needsHealthSync = entry.needsHealthSync || entry.meal.healthKitWriteStatus == .saved || !entry.meal.healthKitSampleIds.isEmpty
        entry.revision = max(entry.revision + 1, Int(Date().timeIntervalSince1970 * 1_000))
        entry.meal.healthSyncVersion = entry.revision
        entry.updatedAt = .now
        try persist(entry, for: userID)
        await synchronizeMeal(meal.id, for: userID, includeHealth: true)
        guard isCurrent(session) else { throw MealOperationError.signInRequired }
        await syncMealAIContextIfNeeded()
        guard isCurrent(session) else { throw MealOperationError.signInRequired }
        await refreshHealthSnapshot()
    }

    func retryPendingMeals(includeHealth: Bool = true) async {
        let session = currentSession
        guard let userID = authenticatedUser?.id else { return }
        do { try ensureLocalMeals(for: userID) } catch { mealSyncStatus = error.localizedDescription; return }
        let ids = storedMeals.filter(\.hasPendingWork).map(\.id)
        for id in ids {
            guard isCurrent(session) else { return }
            await synchronizeMeal(id, for: userID, includeHealth: includeHealth)
        }
    }

    func loadProgressData() async {
        let session = currentSession
        guard let userID = authenticatedUser?.id else { return }
        let end = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now)) ?? .now
        let start = Calendar.current.date(byAdding: .day, value: -7, to: end) ?? end
        progressStatus = "Refreshing your last seven days"
        do { try ensureLocalMeals(for: userID) } catch { progressStatus = "Saved meals could not be opened"; return }
        publishLocalMeals()
        var hasFailure = false
        if userSettings?.syncEnabled != false {
            do {
                let fetchedAt = Date()
                let rows = try await mealRecordSyncFactory().fetchMeals(for: userID, from: start, to: end)
                guard isCurrent(session) else { return }
                try mergeRemoteMeals(rows, from: start, to: end, fetchedAt: fetchedAt, for: userID)
            } catch { guard isCurrent(session) else { return }; hasFailure = true }
        }
        do {
            let entries = try await workoutLogSyncFactory().fetchRecentWorkoutMemory(for: userID, limit: 100)
            guard isCurrent(session) else { return }
            recentWorkoutEntries = entries.filter { $0.log.loggedAt >= start && $0.log.loggedAt < end }
        } catch { guard isCurrent(session) else { return }; hasFailure = true }
        guard isCurrent(session) else { return }
        progressStatus = hasFailure ? "Some history is unavailable · showing saved information" : "Your recorded last seven days"
    }

    private func loadLocalMeals(for userID: UUID) {
        guard mealStoreUserID != userID else { return }
        storedMeals = []
        mealStoreUserID = userID
        do { storedMeals = try localMealStore.load(for: userID); mealStoreLoadError = nil }
        catch { mealStoreLoadError = error; mealSyncStatus = "Saved meals could not be opened. Your records have not been replaced." }
        publishLocalMeals()
    }

    private func ensureLocalMeals(for userID: UUID) throws {
        guard authenticatedUser?.id == userID else { throw MealOperationError.signInRequired }
        loadLocalMeals(for: userID)
        if let mealStoreLoadError { throw mealStoreLoadError }
    }

    private func persist(_ entry: StoredMeal, for userID: UUID) throws {
        guard authenticatedUser?.id == userID, mealStoreUserID == userID else { throw MealOperationError.signInRequired }
        var next = storedMeals.filter { $0.id != entry.id }
        next.append(entry)
        try localMealStore.save(next, for: userID)
        storedMeals = next
        publishLocalMeals()
    }

    private func publishLocalMeals() {
        mealRecords = journalMeals(on: .now)
        let start = Calendar.current.date(byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: .now)) ?? .now
        let end = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now)) ?? .now
        recentMealRecords = storedMeals.filter { !$0.isDeleted && $0.meal.capturedAt >= start && $0.meal.capturedAt < end }
            .map(\.meal).sorted { $0.capturedAt > $1.capturedAt }
        let allowsCloud = userSettings?.syncEnabled != false
        let actionable = storedMeals.filter { entry in
            entry.needsHealthSync || (entry.isDeleted && entry.meal.localPhotoPath != nil)
                || (allowsCloud && (entry.needsCloudSync || entry.needsPhotoUpload || entry.needsPhotoDeletion == true))
        }
        pendingMealOperationCount = actionable.count
        pendingDeletionCount = actionable.filter(\.isDeleted).count
    }

    private func mergeRemoteMeals(_ meals: [MealRecord], from start: Date, to end: Date, fetchedAt: Date, for userID: UUID) throws {
        var next = storedMeals
        for meal in meals {
            if let index = next.firstIndex(where: { $0.id == meal.id }) {
                guard !next[index].isDeleted, !next[index].hasPendingWork,
                      !syncingMealIDs.contains(meal.id), next[index].updatedAt < fetchedAt else { continue }
                var remote = meal
                remote.localPhotoPath = next[index].meal.localPhotoPath
                next[index].meal = remote
                next[index].revision = max(next[index].revision, remote.healthSyncVersion ?? 0)
            } else {
                var imported = StoredMeal(meal: meal, needsCloudSync: false)
                imported.revision = meal.healthSyncVersion ?? imported.revision
                next.append(imported)
            }
        }
        let remoteIDs = Set(meals.map(\.id))
        next.removeAll { entry in
            !entry.isDeleted && !entry.hasPendingWork && !syncingMealIDs.contains(entry.id)
                && entry.updatedAt < fetchedAt && entry.meal.capturedAt >= start && entry.meal.capturedAt < end
                && !remoteIDs.contains(entry.id)
        }
        try localMealStore.save(next, for: userID)
        storedMeals = next
        publishLocalMeals()
    }

    private func synchronizeMeal(_ id: UUID, for userID: UUID, includeHealth: Bool) async {
        let session = currentSession
        guard authenticatedUser?.id == userID, !syncingMealIDs.contains(id),
              var entry = storedMeals.first(where: { $0.id == id }) else { return }
        syncingMealIDs.insert(id)
        defer { syncingMealIDs.remove(id) }
        entry.lastSyncError = nil
        if entry.isDeleted, let path = entry.meal.localPhotoPath {
            do {
                if FileManager.default.fileExists(atPath: path) { try FileManager.default.removeItem(atPath: path) }
                entry.meal.localPhotoPath = nil
                try persist(entry, for: userID)
            } catch { entry.lastSyncError = "Local meal photo removal is waiting to retry." }
        }
        if includeHealth && entry.needsHealthSync {
            do {
                if entry.isDeleted {
                    try await healthService.deleteMealNutrition(mealID: id, sampleIDs: entry.meal.healthKitSampleIds)
                    entry.needsHealthSync = false
                    entry.healthMessage = "Removed from Apple Health"
                } else {
                    let result = try await healthService.writeMealNutrition(entry.meal.finalUserEditedValues,
                        at: entry.meal.capturedAt, mealID: id, version: entry.revision,
                        replacingSampleIDs: entry.meal.healthKitSampleIds)
                    entry.meal.healthKitSampleIds = result.sampleIDs
                    entry.meal.healthKitWriteStatus = result.didWrite ? .saved : .notRequested
                    entry.needsHealthSync = !result.missingFields.isEmpty
                    entry.healthMessage = result.message
                }
                guard isCurrent(session) else { return }
                entry.needsCloudSync = true
                try persist(entry, for: userID)
            } catch {
                entry.healthMessage = "Saved in Velora · Apple Health needs retry: \(error.localizedDescription)"
                entry.lastSyncError = error.localizedDescription
                guard isCurrent(session) else { return }
                try? persist(entry, for: userID)
            }
            await refreshNutritionWriteAuthorizationStatus()
        }
        guard isCurrent(session) else { return }
        if userSettings?.syncEnabled != false {
            if entry.isDeleted, entry.needsPhotoDeletion == true, let path = entry.meal.photoStoragePath {
                do {
                    try await mealPhotoStorageFactory().deleteMealPhoto(storagePath: path)
                    guard isCurrent(session) else { return }
                    entry.needsPhotoDeletion = false
                    try persist(entry, for: userID)
                } catch {
                    guard isCurrent(session) else { return }
                    entry.lastSyncError = "Meal photo removal is waiting to sync."
                }
            }
            if entry.needsPhotoUpload, !entry.isDeleted, let path = entry.meal.localPhotoPath {
                do {
                    let data = try Data(contentsOf: URL(fileURLWithPath: path))
                    let remotePath = try await uploadMealPhoto(data, mealId: id, userId: userID, capturedAt: entry.meal.capturedAt)
                    guard isCurrent(session) else { return }
                    entry.meal.photoStoragePath = remotePath
                    entry.needsPhotoUpload = false
                    entry.needsCloudSync = true
                    try persist(entry, for: userID)
                } catch { guard isCurrent(session) else { return }; entry.lastSyncError = "Meal photo upload is waiting to retry." }
            }
            if entry.needsCloudSync {
                do {
                    let sync = try mealRecordSyncFactory()
                    if entry.isDeleted { try await sync.deleteMeal(id: id, for: userID) }
                    else { try await sync.saveMeal(entry.meal, for: userID) }
                    guard isCurrent(session) else { return }
                    entry.needsCloudSync = false
                } catch { guard isCurrent(session) else { return }; entry.lastSyncError = "Meal changes are waiting to sync." }
            }
        }
        guard isCurrent(session) else { return }
        do {
            try persist(entry, for: userID)
            if userSettings?.syncEnabled == false && !entry.needsHealthSync {
                mealSyncStatus = "Saved on this device · meal sync is off"
            } else {
                mealSyncStatus = entry.hasPendingWork ? "Saved on this device · pending changes can be retried" : "Meal saved"
            }
        } catch { mealSyncStatus = "Saved record retained · synchronization status could not be updated" }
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
