import Foundation

protocol AuthServicing {
    var currentUser: AuthenticatedUser? { get }

    func restoreSessionUser() async -> AuthenticatedUser?
    func signIn(email: String, password: String) async throws -> AuthenticatedUser
    func register(email: String, password: String) async throws -> AuthenticatedUser
    func updatePassword(_ newPassword: String) async throws
    func requestPasswordRecovery(email: String) async throws
    func handleRecoveryCallback(_ url: URL) async throws -> AuthenticatedUser
    func signOut() async throws
}

protocol ProfileSyncing {
    func upsertProfile(_ profile: UserProfile) async throws
    func fetchProfile(for userId: UUID) async throws -> UserProfile?
}

protocol ImportantNotesSyncing {
    func replaceActiveNotes(_ notes: [String], for userId: UUID) async throws
    func fetchActiveNotes(for userId: UUID) async throws -> [String]
}

protocol AIContextSyncing {
    func upsertContext(for profile: UserProfile) async throws
    func updateRecentMealSummary(_ summary: String, for userId: UUID) async throws
}

protocol CoachMemorySyncing {
    func fetchMemory(for userId: UUID) async throws -> CoachMemorySummary?
    func upsertMemory(_ memory: CoachMemorySummary, for userId: UUID) async throws
}

protocol CoachSnapshotSyncing {
    func fetchSnapshot(for userId: UUID, on date: Date) async throws -> CoachSnapshot?
    func saveSnapshot(_ snapshot: CoachSnapshot, coachMemory: CoachMemorySummary?) async throws
}

protocol MealRecordSyncing {
    func fetchMeals(for userId: UUID, on date: Date) async throws -> [MealRecord]
    func fetchMeals(for userId: UUID, from start: Date, to end: Date) async throws -> [MealRecord]
    func saveMeal(_ meal: MealRecord, for userId: UUID) async throws
    func deleteMeal(id: UUID, for userId: UUID) async throws
}

protocol MealDetailTemplateSyncing {
    func fetchTemplates(for userId: UUID, limit: Int) async throws -> [MealDetailTemplate]
    func upsertTemplate(title: String, details: String, sourceMealRecordId: UUID?, for userId: UUID) async throws -> MealDetailTemplate
}

protocol MealPhotoStoring {
    func uploadMealPhoto(_ imageData: Data, mealId: UUID, userId: UUID, capturedAt: Date) async throws -> String
    func downloadMealPhoto(storagePath: String) async throws -> Data
    func deleteMealPhoto(storagePath: String) async throws
}

protocol UserSettingsSyncing {
    func fetchSettings(for userId: UUID) async throws -> UserSettings?
    func saveSettings(_ settings: UserSettings) async throws
}

protocol CheckInSyncing {
    func fetchLatestCheckIn(for userId: UUID) async throws -> CheckIn?
    func saveCheckIn(_ checkIn: CheckIn) async throws
}

protocol CoachingResultSyncing {
    func fetchDietResult(for userId: UUID, on date: Date) async throws -> DietCoachResult?
    func saveDietResult(_ result: DietCoachResult) async throws
    func fetchWorkoutResult(for userId: UUID, on date: Date) async throws -> WorkoutCoachResult?
    func saveWorkoutResult(_ result: WorkoutCoachResult) async throws
}

protocol WorkoutLogSyncing {
    func fetchWorkoutLog(for workoutResultId: UUID) async throws -> WorkoutLog?
    func fetchRecentWorkoutMemory(for userId: UUID, limit: Int) async throws -> [WorkoutMemoryEntry]
    func saveWorkoutLog(_ log: WorkoutLog) async throws
}

@MainActor
protocol HealthServicing {
    func requestReadAuthorizationIfNeeded() async throws
    func requestNutritionWriteAuthorization() async throws
    func nutritionWriteAuthorizationStatus() async -> HealthNutritionWriteAuthorizationStatus
    func fetchTodaySnapshot() async throws -> HealthSnapshot
    func fetchRecentTrends(days: Int) async throws -> HealthTrendSummary
    func writeMealNutrition(_ values: MealEstimateResult, at date: Date) async throws -> [String]
    func writeMealNutrition(_ values: MealEstimateResult, at date: Date, mealID: UUID, version: Int, replacingSampleIDs: [String]) async throws -> HealthMealWriteResult
    func deleteMealNutrition(mealID: UUID, sampleIDs: [String]) async throws
}

enum HealthNutritionWriteAuthorizationStatus: Equatable {
    case authorized
    case partial(authorized: [String], missing: [String])
    case deniedOrMissing(missing: [String])
    case unavailable(String)
}

struct MealSaveResult {
    var didSaveToAppleHealth: Bool
    var appleHealthMessage: String?
}

protocol CoachServicing {
    func generateDailyCards(
        profile: UserProfile,
        snapshot: HealthSnapshot,
        trends: HealthTrendSummary?,
        coachMemory: CoachMemorySummary?
    ) async throws -> CoachGeneration
}

protocol MealEstimating {
    func estimateMeal(from imageData: Data, details: String, profile: UserProfile) async throws -> MealEstimateResult
}

protocol CoachingResultGenerating {
    func generateDietResult(
        userId: UUID,
        profile: UserProfile,
        healthSnapshot: HealthSnapshot,
        meals: [MealRecord],
        latestCheckIn: CheckIn?,
        coachMemory: CoachMemorySummary?
    ) async throws -> DietCoachResult

    func generateWorkoutResult(
        userId: UUID,
        profile: UserProfile,
        healthSnapshot: HealthSnapshot,
        latestCheckIn: CheckIn,
        workoutMemory: WorkoutMemorySummary?,
        coachMemory: CoachMemorySummary?
    ) async throws -> WorkoutCoachResult
}
