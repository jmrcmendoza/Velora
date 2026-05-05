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

    private let healthService: HealthServicing
    private let coachServiceFactory: () throws -> CoachServicing

    init(
        healthService: HealthServicing = HealthKitService(),
        coachServiceFactory: @escaping () throws -> CoachServicing = { try DailyCoachService() }
    ) {
        self.healthService = healthService
        self.coachServiceFactory = coachServiceFactory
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
