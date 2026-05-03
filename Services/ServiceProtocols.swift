import Foundation

protocol AuthServicing {
    func signIn(email: String, password: String) async throws
    func register(email: String, password: String) async throws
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

