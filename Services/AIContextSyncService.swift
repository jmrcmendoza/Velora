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
        let state = AIContextState(
            userId: profile.id,
            profileSummary: Self.makeProfileSummary(from: profile),
            latestImportantNotes: profile.importantNotes,
            last7DaysSummary: nil,
            recentMealSummary: nil,
            lastCoachSnapshotId: nil,
            updatedAt: .now
        )

        try await client
            .from("ai_context_states")
            .upsert(AIContextStateRow(state: state), onConflict: "user_id")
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

        return parts.joined(separator: "\n")
    }

    static func formattedNumber(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }
}

private struct AIContextStateRow: Encodable {
    var userId: UUID
    var profileSummary: String
    var latestImportantNotes: [String]
    var last7DaysSummary: String?
    var recentMealSummary: String?
    var lastCoachSnapshotId: UUID?
    var promptContext: [String: String]

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case profileSummary = "profile_summary"
        case latestImportantNotes = "latest_important_notes"
        case last7DaysSummary = "last_7_days_summary"
        case recentMealSummary = "recent_meal_summary"
        case lastCoachSnapshotId = "last_coach_snapshot_id"
        case promptContext = "prompt_context"
    }

    init(state: AIContextState) {
        userId = state.userId
        profileSummary = state.profileSummary
        latestImportantNotes = state.latestImportantNotes
        last7DaysSummary = state.last7DaysSummary
        recentMealSummary = state.recentMealSummary
        lastCoachSnapshotId = state.lastCoachSnapshotId
        promptContext = [
            "source": "onboarding",
            "updated_at": ISO8601DateFormatter().string(from: state.updatedAt)
        ]
    }
}
