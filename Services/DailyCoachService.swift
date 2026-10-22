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

    func generateDailyCards(
        profile: UserProfile,
        snapshot: HealthSnapshot,
        trends: HealthTrendSummary?,
        coachMemory: CoachMemorySummary?
    ) async throws -> CoachGeneration {
        let currentMemoryKey = CoachCacheKey.make(kind: "daily", profile: profile, components: [
            coachMemory?.memoryKey ?? "empty", CoachCacheKey.healthFingerprint(snapshot), CoachCacheKey.digest(trends)
        ])
        if let cachedSnapshot = try? await snapshotSyncService.fetchSnapshot(for: profile.id, on: snapshot.date) {
            if cachedSnapshot.coachMemoryKey == currentMemoryKey && !cachedSnapshot.cards.isEmpty
                && (!isAICoachingEnabled || cachedSnapshot.model != "local-rules-v1") {
                return CoachGeneration(cards: cachedSnapshot.cards, model: cachedSnapshot.model)
            }
        }

        let generation = try await makeCards(profile: profile, snapshot: snapshot, trends: trends, coachMemory: coachMemory)
        let coachSnapshot = CoachSnapshot(
            id: UUID(),
            userId: profile.id,
            snapshotDate: calendar.startOfDay(for: snapshot.date),
            healthSnapshot: snapshot,
            cards: generation.cards,
            model: generation.model,
            coachMemoryKey: currentMemoryKey,
            createdAt: .now
        )

        try? await snapshotSyncService.saveSnapshot(coachSnapshot, coachMemory: coachMemory ?? .empty)
        return generation
    }

    private func makeCards(
        profile: UserProfile,
        snapshot: HealthSnapshot,
        trends: HealthTrendSummary?,
        coachMemory: CoachMemorySummary?
    ) async throws -> CoachGeneration {
        guard isAICoachingEnabled, let remoteCoachService else {
            return Self.makeFallbackGeneration(profile: profile, snapshot: snapshot, coachMemory: coachMemory)
        }

        do {
            return try await remoteCoachService.generateDailyCards(
                profile: profile,
                snapshot: snapshot,
                trends: trends,
                coachMemory: coachMemory
            )
        } catch {
            return Self.makeFallbackGeneration(profile: profile, snapshot: snapshot, coachMemory: coachMemory)
        }
    }
}

private extension DailyCoachService {
    static func makeFallbackGeneration(
        profile: UserProfile,
        snapshot: HealthSnapshot,
        coachMemory: CoachMemorySummary?
    ) -> CoachGeneration {
        CoachGeneration(
            cards: makeFallbackCards(profile: profile, snapshot: snapshot, coachMemory: coachMemory ?? .empty),
            model: "local-rules-v1"
        )
    }

    static func makeFallbackCards(profile: UserProfile, snapshot: HealthSnapshot, coachMemory: CoachMemorySummary) -> [CoachCard] {
        [
            foodCard(profile: profile, snapshot: snapshot, coachMemory: coachMemory),
            movementCard(profile: profile, snapshot: snapshot, coachMemory: coachMemory),
            lifestyleCard(profile: profile, snapshot: snapshot, coachMemory: coachMemory)
        ]
    }

    static func foodCard(profile: UserProfile, snapshot: HealthSnapshot, coachMemory: CoachMemorySummary) -> CoachCard {
        guard let protein = snapshot.value(for: .protein) else {
            return CoachCard(id: UUID(), type: .food, title: "Start with your next meal",
                summary: "There is no readable nutrition record from Apple Health yet. That does not mean you have not eaten.",
                action: "Review a meal in Velora or choose a balanced meal that fits your preferences.",
                whyThisToday: "Nutrition records can be incomplete or unavailable.", confidence: 0.5)
        }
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
            whyThisToday: coachMemory.nutritionPatterns.note,
            confidence: 0.64
        )
    }

    static func movementCard(profile: UserProfile, snapshot: HealthSnapshot, coachMemory: CoachMemorySummary) -> CoachCard {
        guard let steps = snapshot.value(for: .steps), let exercise = snapshot.value(for: .exercise) else {
            return CoachCard(id: UUID(), type: .workout, title: "Choose movement that fits",
                summary: "Activity data is unavailable or incomplete. Your check-in can guide a comfortable session.",
                action: "Check in before choosing a workout, or take an easy movement break if it feels right.",
                whyThisToday: "Missing readings are not treated as zero activity.", confidence: 0.5)
        }
        let isLowMovement = steps < 5_000 && exercise < 20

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
            whyThisToday: coachMemory.movementPatterns.note,
            confidence: 0.68
        )
    }

    static func lifestyleCard(profile: UserProfile, snapshot: HealthSnapshot, coachMemory: CoachMemorySummary) -> CoachCard {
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
            whyThisToday: coachMemory.safetyFlags.isEmpty ? coachMemory.readinessPatterns.note : "Guardrails today: \(coachMemory.safetyFlags.joined(separator: ", ")). Sleep shows \(sleepText).",
            confidence: 0.58
        )
    }
}
