import Foundation

protocol AuthServicing {
    var currentUser: AuthenticatedUser? { get }

    func signIn(email: String, password: String) async throws -> AuthenticatedUser
    func register(email: String, password: String) async throws -> AuthenticatedUser
    func signOut() async throws
}

protocol ProfileSyncing {
    func upsertProfile(_ profile: UserProfile) async throws
}

protocol ImportantNotesSyncing {
    func replaceActiveNotes(_ notes: [String], for userId: UUID) async throws
}

protocol AIContextSyncing {
    func upsertContext(for profile: UserProfile) async throws
}

protocol HealthServicing {
    func requestAuthorization() async throws
    func fetchTodaySnapshot() async throws -> HealthSnapshot
}

protocol CoachServicing {
    func generateDailyCards(profile: UserProfile, snapshot: HealthSnapshot) async throws -> [CoachCard]
}

protocol MealEstimating {
    func estimateMeal(from imageData: Data, profile: UserProfile) async throws -> MealEstimateResult
}
