import Foundation

@MainActor
final class AppState: ObservableObject {
    @Published var hasCompletedOnboarding = false
    @Published var profile = UserProfile.empty
    @Published var healthSnapshot = HealthSnapshot.placeholder
    @Published var coachCards = CoachCard.placeholderCards

    func completeOnboarding(with profile: UserProfile) {
        self.profile = profile
        hasCompletedOnboarding = true
    }
}

