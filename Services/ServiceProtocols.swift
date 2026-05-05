import Foundation

protocol AuthServicing {
    var currentUser: AuthenticatedUser? { get }

    func signIn(email: String, password: String) async throws -> AuthenticatedUser
    func register(email: String, password: String) async throws -> AuthenticatedUser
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
}

protocol CoachSnapshotSyncing {
    func fetchSnapshot(for userId: UUID, on date: Date) async throws -> CoachSnapshot?
    func saveSnapshot(_ snapshot: CoachSnapshot) async throws
}

protocol MealRecordSyncing {
    func fetchMeals(for userId: UUID, on date: Date) async throws -> [MealRecord]
    func saveMeal(_ meal: MealRecord, for userId: UUID) async throws
}

protocol CheckInSyncing {
    func fetchLatestCheckIn(for userId: UUID) async throws -> CheckIn?
    func saveCheckIn(_ checkIn: CheckIn) async throws
}

@MainActor
protocol HealthServicing {
    func requestAuthorization() async throws
    func fetchTodaySnapshot() async throws -> HealthSnapshot
}

protocol CoachServicing {
    func generateDailyCards(profile: UserProfile, snapshot: HealthSnapshot) async throws -> CoachGeneration
}

protocol MealEstimating {
    func estimateMeal(from imageData: Data, details: String, profile: UserProfile) async throws -> MealEstimateResult
}
