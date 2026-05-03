import Foundation
import Supabase

final class ProfileSyncService: ProfileSyncing {
    private let client: SupabaseClient

    init(supabaseService: SupabaseService) {
        client = supabaseService.client
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func upsertProfile(_ profile: UserProfile) async throws {
        let row = ProfileRow(profile: profile)

        try await client
            .from("profiles")
            .upsert(row, onConflict: "id")
            .execute()
    }
}

private struct ProfileRow: Encodable {
    var id: UUID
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
    var onboardingCompletedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case ageRange = "age_range"
        case sex
        case heightCm = "height_cm"
        case currentWeightKg = "current_weight_kg"
        case targetBodyDirection = "target_body_direction"
        case activityLevel = "activity_level"
        case dietaryPreferences = "dietary_preferences"
        case dietaryRestrictions = "dietary_restrictions"
        case typicalMealSchedule = "typical_meal_schedule"
        case coachingTone = "coaching_tone"
        case onboardingCompletedAt = "onboarding_completed_at"
    }

    init(profile: UserProfile) {
        id = profile.id
        displayName = profile.displayName
        ageRange = profile.ageRange?.databaseValue
        sex = profile.sex?.databaseValue
        heightCm = profile.heightCm
        currentWeightKg = profile.currentWeightKg
        targetBodyDirection = profile.targetBodyDirection.databaseValue
        activityLevel = profile.activityLevel.databaseValue
        dietaryPreferences = profile.dietaryPreferences
        dietaryRestrictions = profile.dietaryRestrictions
        typicalMealSchedule = profile.typicalMealSchedule
        coachingTone = profile.coachingTone.databaseValue
        onboardingCompletedAt = .now
    }
}

private extension AgeRange {
    var databaseValue: String {
        switch self {
        case .under18:
            "under_18"
        case .eighteenTo24:
            "18_24"
        case .twentyFiveTo34:
            "25_34"
        case .thirtyFiveTo44:
            "35_44"
        case .fortyFiveTo54:
            "45_54"
        case .fiftyFivePlus:
            "55_plus"
        }
    }
}

private extension BiologicalSex {
    var databaseValue: String {
        switch self {
        case .female:
            "female"
        case .male:
            "male"
        case .preferNotToSay:
            "prefer_not_to_say"
        }
    }
}

private extension TargetBodyDirection {
    var databaseValue: String {
        switch self {
        case .leaner:
            "leaner"
        case .buildMuscle:
            "build_muscle"
        case .maintain:
            "maintain_current_body"
        case .performance:
            "fitness_performance"
        }
    }
}

private extension ActivityLevel {
    var databaseValue: String {
        switch self {
        case .light:
            "light"
        case .moderate:
            "moderate"
        case .active:
            "active"
        case .veryActive:
            "very_active"
        }
    }
}

private extension CoachingTone {
    var databaseValue: String {
        switch self {
        case .calm:
            "calm"
        case .direct:
            "direct"
        case .encouraging:
            "encouraging"
        }
    }
}

