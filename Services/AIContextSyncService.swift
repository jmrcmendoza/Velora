import Foundation
import Supabase

final class AIContextSyncService: AIContextSyncing {
    private let client: SupabaseClient

    init(supabaseService: SupabaseService) {
        client = supabaseService.client
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func upsertContext(for profile: UserProfile) async throws {
        try await client
            .from("ai_context_states")
            .upsert(ProfileAIContextStateRow(profile: profile), onConflict: "user_id")
            .execute()
    }

    func updateRecentMealSummary(_ summary: String, for userId: UUID) async throws {
        try await client
            .from("ai_context_states")
            .upsert(MealAIContextStateRow(userId: userId, summary: summary), onConflict: "user_id")
            .execute()
    }
}

final class CoachMemorySyncService: CoachMemorySyncing {
    private let client: SupabaseClient

    init(supabaseService: SupabaseService) {
        client = supabaseService.client
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func fetchMemory(for userId: UUID) async throws -> CoachMemorySummary? {
        let rows: [CoachMemoryRow] = try await client
            .from("coach_memory")
            .select()
            .eq("user_id", value: userId.uuidString)
            .limit(1)
            .execute()
            .value

        return rows.first?.summary
    }

    func upsertMemory(_ memory: CoachMemorySummary, for userId: UUID) async throws {
        try await client
            .from("coach_memory")
            .upsert(CoachMemoryRow(userId: userId, summary: memory), onConflict: "user_id")
            .execute()
    }
}

private extension AIContextSyncService {
    static func makeProfileSummary(from profile: UserProfile) -> String {
        var parts = [
            "Goal: \(profile.targetBodyDirection.rawValue)",
            "Activity: \(profile.activityLevel.rawValue)",
            "Coaching tone: \(profile.coachingTone.rawValue)"
        ]

        if let ageRange = profile.ageRange {
            parts.append("Age range: \(ageRange.rawValue)")
        }

        if let sex = profile.sex {
            parts.append("Sex: \(sex.rawValue)")
        }

        if let heightCm = profile.heightCm {
            parts.append("Height: \(Self.formattedNumber(heightCm)) cm")
        }

        if let currentWeightKg = profile.currentWeightKg {
            parts.append("Current weight: \(Self.formattedNumber(currentWeightKg)) kg")
        }

        if !profile.dietaryPreferences.isEmpty {
            parts.append("Dietary preferences: \(profile.dietaryPreferences.joined(separator: ", "))")
        }

        if !profile.dietaryRestrictions.isEmpty {
            parts.append("Dietary restrictions: \(profile.dietaryRestrictions.joined(separator: ", "))")
        }

        if !profile.typicalMealSchedule.isEmpty {
            parts.append("Typical meal schedule: \(profile.typicalMealSchedule)")
        }

        parts.append("Workout location: \(profile.workoutLocation.rawValue)")
        parts.append("Training experience: \(profile.trainingExperience.rawValue)")
        parts.append("Current fitness level: \(profile.currentFitnessLevel.rawValue)")
        parts.append("Preferred workout duration: \(profile.preferredWorkoutDurationMinutes) minutes")
        parts.append("Weekly workout target: \(profile.weeklyWorkoutTarget)")

        if !profile.availableEquipment.isEmpty {
            parts.append("Available equipment: \(profile.availableEquipment.joined(separator: ", "))")
        }

        if !profile.preferredFocusAreas.isEmpty {
            parts.append("Preferred workout focus areas: \(profile.preferredFocusAreas.joined(separator: ", "))")
        }

        if !profile.preferredExercises.isEmpty {
            parts.append("Preferred exercises: \(profile.preferredExercises.joined(separator: ", "))")
        }

        if !profile.dislikedExercises.isEmpty {
            parts.append("Disliked exercises: \(profile.dislikedExercises.joined(separator: ", "))")
        }

        if !profile.workoutLimitationsNote.isEmpty {
            parts.append("Workout limitations: \(profile.workoutLimitationsNote)")
        }

        return parts.joined(separator: "\n")
    }

    static func formattedNumber(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }
}

private struct ProfileAIContextStateRow: Encodable {
    var userId: UUID
    var profileSummary: String
    var latestImportantNotes: [String]
    var promptContext: [String: String]

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case profileSummary = "profile_summary"
        case latestImportantNotes = "latest_important_notes"
        case promptContext = "prompt_context"
    }

    init(profile: UserProfile) {
        userId = profile.id
        profileSummary = AIContextSyncService.makeProfileSummary(from: profile)
        latestImportantNotes = profile.importantNotes
        promptContext = [
            "source": "onboarding",
            "updated_at": ISO8601DateFormatter().string(from: .now)
        ]
    }
}

private struct MealAIContextStateRow: Encodable {
    var userId: UUID
    var recentMealSummary: String
    var promptContext: [String: String]

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case recentMealSummary = "recent_meal_summary"
        case promptContext = "prompt_context"
    }

    init(userId: UUID, summary: String) {
        self.userId = userId
        recentMealSummary = summary
        promptContext = [
            "source": "meal_records",
            "updated_at": ISO8601DateFormatter().string(from: .now)
        ]
    }
}

private struct CoachMemoryRow: Codable {
    var userId: UUID
    var summaryText: String
    var nutritionPatterns: NutritionMemoryPatterns
    var movementPatterns: MovementMemoryPatterns
    var readinessPatterns: ReadinessMemoryPatterns
    var safetyFlags: [String]
    var memoryKey: String

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case summaryText = "summary"
        case nutritionPatterns = "nutrition_patterns"
        case movementPatterns = "movement_patterns"
        case readinessPatterns = "readiness_patterns"
        case safetyFlags = "safety_flags"
        case memoryKey = "memory_key"
    }

    init(userId: UUID, summary: CoachMemorySummary) {
        self.userId = userId
        summaryText = summary.summary
        nutritionPatterns = summary.nutritionPatterns
        movementPatterns = summary.movementPatterns
        readinessPatterns = summary.readinessPatterns
        safetyFlags = summary.safetyFlags
        memoryKey = summary.memoryKey
    }

    var summary: CoachMemorySummary {
        CoachMemorySummary(
            summary: summaryText,
            nutritionPatterns: nutritionPatterns,
            movementPatterns: movementPatterns,
            readinessPatterns: readinessPatterns,
            safetyFlags: safetyFlags,
            memoryKey: memoryKey
        )
    }
}
