import Foundation

final class DailyCoachService: CoachServicing {
    private let snapshotSyncService: CoachSnapshotSyncing
    private let remoteCoachService: CoachServicing?
    private let isAICoachingEnabled: Bool
    private let calendar: Calendar

    init(
        snapshotSyncService: CoachSnapshotSyncing,
        remoteCoachService: CoachServicing? = nil,
        isAICoachingEnabled: Bool = AppConfig.isAICoachingEnabled,
        calendar: Calendar = .current
    ) {
        self.snapshotSyncService = snapshotSyncService
        self.remoteCoachService = remoteCoachService
        self.isAICoachingEnabled = isAICoachingEnabled
        self.calendar = calendar
    }

    convenience init() throws {
        let supabaseService = try SupabaseService()
        self.init(
            snapshotSyncService: CoachSnapshotSyncService(supabaseService: supabaseService),
            remoteCoachService: EdgeCoachService(supabaseService: supabaseService)
        )
    }

    func generateDailyCards(profile: UserProfile, snapshot: HealthSnapshot, trends: HealthTrendSummary?) async throws -> CoachGeneration {
        if let cachedSnapshot = try await snapshotSyncService.fetchSnapshot(for: profile.id, on: snapshot.date) {
            return CoachGeneration(cards: cachedSnapshot.cards, model: cachedSnapshot.model)
        }

        let generation = try await makeCards(profile: profile, snapshot: snapshot, trends: trends)
        let coachSnapshot = CoachSnapshot(
            id: UUID(),
            userId: profile.id,
            snapshotDate: calendar.startOfDay(for: snapshot.date),
            healthSnapshot: snapshot,
            cards: generation.cards,
            model: generation.model,
            createdAt: .now
        )

        try await snapshotSyncService.saveSnapshot(coachSnapshot)
        return generation
    }

    private func makeCards(profile: UserProfile, snapshot: HealthSnapshot, trends: HealthTrendSummary?) async throws -> CoachGeneration {
        guard isAICoachingEnabled, let remoteCoachService else {
            return Self.makeFallbackGeneration(profile: profile, snapshot: snapshot)
        }

        do {
            return try await remoteCoachService.generateDailyCards(profile: profile, snapshot: snapshot, trends: trends)
        } catch {
            return Self.makeFallbackGeneration(profile: profile, snapshot: snapshot)
        }
    }
}

private extension DailyCoachService {
    static func makeFallbackGeneration(profile: UserProfile, snapshot: HealthSnapshot) -> CoachGeneration {
        CoachGeneration(
            cards: makeFallbackCards(profile: profile, snapshot: snapshot),
            model: "local-rules-v1"
        )
    }

    static func makeFallbackCards(profile: UserProfile, snapshot: HealthSnapshot) -> [CoachCard] {
        [
            foodCard(profile: profile, snapshot: snapshot),
            movementCard(profile: profile, snapshot: snapshot),
            lifestyleCard(profile: profile, snapshot: snapshot)
        ]
    }

    static func foodCard(profile: UserProfile, snapshot: HealthSnapshot) -> CoachCard {
        let protein = snapshot.dietaryTotals.proteinG
        let goalPhrase: String

        switch profile.targetBodyDirection {
        case .leaner:
            goalPhrase = "support a leaner goal"
        case .buildMuscle:
            goalPhrase = "support muscle building"
        case .maintain:
            goalPhrase = "keep the day steady"
        case .performance:
            goalPhrase = "support performance"
        }

        return CoachCard(
            id: UUID(),
            type: .food,
            title: protein >= 80 ? "Keep meals balanced" : "Prioritize protein next",
            summary: protein >= 80
                ? "Your logged protein already has a useful base today."
                : "Your logged protein looks light so far. A simple protein anchor can help \(goalPhrase).",
            action: protein >= 80
                ? "For the next meal, pair a protein source with fiber-rich carbs or vegetables."
                : "Choose a clear protein source at your next meal, then add vegetables or fruit.",
            whyThisToday: "Based on today's logged nutrition and your \(profile.targetBodyDirection.rawValue.lowercased()) goal.",
            confidence: 0.64
        )
    }

    static func movementCard(profile: UserProfile, snapshot: HealthSnapshot) -> CoachCard {
        let isLowMovement = snapshot.steps < 5_000 && snapshot.exerciseMinutes < 20

        return CoachCard(
            id: UUID(),
            type: .workout,
            title: isLowMovement ? "Add an easy movement block" : "Maintain the movement rhythm",
            summary: isLowMovement
                ? "Today is still recoverable without making it a heavy training day."
                : "Your activity already has momentum, so the next move can stay simple.",
            action: isLowMovement
                ? "Take a 15 to 25 minute walk or do a short bodyweight circuit."
                : "Use a light walk, mobility work, or a short strength session if it fits.",
            whyThisToday: "Steps: \(snapshot.steps.formatted()), exercise: \(snapshot.exerciseMinutes) minutes.",
            confidence: 0.68
        )
    }

    static func lifestyleCard(profile: UserProfile, snapshot: HealthSnapshot) -> CoachCard {
        let sleepText = snapshot.sleepHours.map {
            "\($0.formatted(.number.precision(.fractionLength(1)))) hours"
        } ?? "not enough synced sleep data"

        return CoachCard(
            id: UUID(),
            type: .lifestyle,
            title: "Keep recovery visible",
            summary: "Your coaching should account for energy, sleep, and schedule, not just workouts and meals.",
            action: profile.importantNotes.isEmpty
                ? "Add a note if today has stress, soreness, travel, or schedule constraints."
                : "Use your saved notes as guardrails when choosing meals and movement today.",
            whyThisToday: "Synced sleep shows \(sleepText), with \(profile.importantNotes.count) active important note(s).",
            confidence: 0.58
        )
    }
}
