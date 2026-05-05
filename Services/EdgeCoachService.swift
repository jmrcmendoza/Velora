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

    func generateDailyCards(profile: UserProfile, snapshot: HealthSnapshot) async throws -> CoachGeneration {
        let request = DailyCoachRequest(profile: profile, healthSnapshot: snapshot)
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

    init(profile: UserProfile, healthSnapshot: HealthSnapshot) {
        self.profile = ProfilePayload(profile: profile)
        self.healthSnapshot = HealthSnapshotPayload(snapshot: healthSnapshot)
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
    var bodyMassKg: Double?
    var dietaryTotals: DietaryTotals

    init(snapshot: HealthSnapshot) {
        date = ISO8601DateFormatter().string(from: snapshot.date)
        steps = snapshot.steps
        activeEnergyKcal = snapshot.activeEnergyKcal
        exerciseMinutes = snapshot.exerciseMinutes
        sleepHours = snapshot.sleepHours
        bodyMassKg = snapshot.bodyMassKg
        dietaryTotals = snapshot.dietaryTotals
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
