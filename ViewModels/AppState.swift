import Foundation

@MainActor
final class AppState: ObservableObject {
    @Published var hasCompletedOnboarding = false
    @Published var authenticatedUser: AuthenticatedUser?
    @Published var profile = UserProfile.empty
    @Published var healthSnapshot = HealthSnapshot.placeholder
    @Published var healthSyncStatus = "Health sync ready"
    @Published var coachCards = CoachCard.placeholderCards

    private let healthService: HealthServicing

    init(healthService: HealthServicing = HealthKitService()) {
        self.healthService = healthService
    }

    func completeOnboarding(with profile: UserProfile, user: AuthenticatedUser) {
        authenticatedUser = user
        self.profile = profile
        hasCompletedOnboarding = true
    }

    func refreshHealthSnapshot() async {
        do {
            healthSyncStatus = "Connecting to Apple Health"
            try await healthService.requestAuthorization()
            healthSnapshot = try await healthService.fetchTodaySnapshot()
            healthSyncStatus = "Health sync updated"
        } catch {
            healthSyncStatus = error.localizedDescription
        }
    }
}
