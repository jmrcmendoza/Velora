import Foundation
import Supabase

final class EdgeCoachService: CoachServicing {
    private let client: SupabaseClient

    init(supabaseService: SupabaseService) {
        client = supabaseService.client
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func generateDailyCards(
        profile: UserProfile,
        snapshot: HealthSnapshot,
        trends: HealthTrendSummary?,
        coachMemory: CoachMemorySummary?
    ) async throws -> CoachGeneration {
        let request = DailyCoachRequest(
            profile: profile,
            healthSnapshot: snapshot,
            healthTrends: trends,
            coachMemory: coachMemory ?? .empty
        )
        let response: DailyCoachResponse = try await client.functions.invoke(
            "daily-coach",
            options: FunctionInvokeOptions(body: request)
        )

        return CoachGeneration(
            cards: response.cards.map(\.coachCard),
            model: response.model ?? "edge-daily-coach"
        )
    }
}

private struct DailyCoachRequest: Encodable {
    var profile: ProfilePayload
    var healthSnapshot: HealthSnapshotPayload
    var healthTrends: HealthTrendPayload?
    var coachMemory: CoachMemoryPromptPayload

    init(
        profile: UserProfile,
        healthSnapshot: HealthSnapshot,
        healthTrends: HealthTrendSummary?,
        coachMemory: CoachMemorySummary
    ) {
        self.profile = ProfilePayload(profile: profile)
        self.healthSnapshot = HealthSnapshotPayload(snapshot: healthSnapshot)
        self.healthTrends = healthTrends.map(HealthTrendPayload.init)
        self.coachMemory = coachMemory.promptPayload
    }
}

private struct ProfilePayload: Encodable {
    var displayName: String
    var ageRange: String?
    var sex: String?
    var heightCm: Double?
    var currentWeightKg: Double?
    var targetBodyDirection: String
    var activityLevel: String
    var dietaryPreferences: [String]
    var dietaryRestrictions: [String]
    var typicalMealSchedule: String
    var coachingTone: String
    var importantNotes: [String]

    init(profile: UserProfile) {
        displayName = profile.displayName
        ageRange = profile.ageRange?.rawValue
        sex = profile.sex?.rawValue
        heightCm = profile.heightCm
        currentWeightKg = profile.currentWeightKg
        targetBodyDirection = profile.targetBodyDirection.rawValue
        activityLevel = profile.activityLevel.rawValue
        dietaryPreferences = profile.dietaryPreferences
        dietaryRestrictions = profile.dietaryRestrictions
        typicalMealSchedule = profile.typicalMealSchedule
        coachingTone = profile.coachingTone.rawValue
        importantNotes = profile.importantNotes
    }
}

private struct HealthSnapshotPayload: Encodable {
    var date: String
    var steps: Int
    var activeEnergyKcal: Double
    var exerciseMinutes: Int
    var sleepHours: Double?
    var workouts: [WorkoutSummary]
    var bodyMassKg: Double?
    var dietaryTotals: DietaryTotals
    var metricAvailability: [String: HealthMetricAvailability]?

    init(snapshot: HealthSnapshot) {
        date = ISO8601DateFormatter().string(from: snapshot.date)
        steps = snapshot.steps
        activeEnergyKcal = snapshot.activeEnergyKcal
        exerciseMinutes = snapshot.exerciseMinutes
        sleepHours = snapshot.sleepHours
        workouts = snapshot.workouts
        bodyMassKg = snapshot.bodyMassKg
        dietaryTotals = snapshot.dietaryTotals
        metricAvailability = snapshot.metricAvailability
    }
}

private struct HealthTrendPayload: Encodable {
    var steps: [HealthMetricTrendPoint]
    var activeEnergy: [HealthMetricTrendPoint]
    var exercise: [HealthMetricTrendPoint]
    var sleep: [HealthMetricTrendPoint]

    init(trends: HealthTrendSummary) {
        steps = Array(trends.steps.suffix(7))
        activeEnergy = Array(trends.activeEnergy.suffix(7))
        exercise = Array(trends.exercise.suffix(7))
        sleep = Array(trends.sleep.suffix(7))
    }
}

private struct DailyCoachResponse: Decodable {
    var cards: [CoachCardPayload]
    var model: String?
}

private struct CoachCardPayload: Decodable {
    var type: CoachCardType
    var title: String
    var summary: String
    var action: String
    var whyThisToday: String
    var confidence: Double

    var coachCard: CoachCard {
        CoachCard(
            id: UUID(),
            type: type,
            title: title,
            summary: summary,
            action: action,
            whyThisToday: whyThisToday,
            confidence: confidence
        )
    }
}
