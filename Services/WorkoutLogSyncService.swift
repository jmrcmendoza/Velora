import Foundation
import Supabase

final class WorkoutLogSyncService: WorkoutLogSyncing {
    private let client: SupabaseClient

    init(supabaseService: SupabaseService) {
        client = supabaseService.client
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func fetchWorkoutLog(for workoutResultId: UUID) async throws -> WorkoutLog? {
        let rows: [WorkoutLogRow] = try await client
            .from("workout_logs")
            .select()
            .eq("workout_result_id", value: workoutResultId.uuidString)
            .limit(1)
            .execute()
            .value

        return rows.first?.workoutLog
    }

    func saveWorkoutLog(_ log: WorkoutLog) async throws {
        let row = WorkoutLogRow(log: log)

        try await client
            .from("workout_logs")
            .upsert(row, onConflict: "workout_result_id")
            .execute()
    }
}

private struct WorkoutLogRow: Codable {
    var id: UUID
    var userId: UUID
    var workoutResultId: UUID
    var loggedAt: Date
    var status: String
    var actualDurationMinutes: Int
    var difficultyRating: Int?
    var fatigueRating: Int?
    var painLevel: String
    var painNote: String
    var skippedExercises: [String]
    var postWorkoutEnergyLevel: Int?
    var reflectionNote: String
    var createdAt: Date?
    var updatedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case workoutResultId = "workout_result_id"
        case loggedAt = "logged_at"
        case status
        case actualDurationMinutes = "actual_duration_minutes"
        case difficultyRating = "difficulty_rating"
        case fatigueRating = "fatigue_rating"
        case painLevel = "pain_level"
        case painNote = "pain_note"
        case skippedExercises = "skipped_exercises"
        case postWorkoutEnergyLevel = "post_workout_energy_level"
        case reflectionNote = "reflection_note"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    init(log: WorkoutLog) {
        id = log.id
        userId = log.userId
        workoutResultId = log.workoutResultId
        loggedAt = log.loggedAt
        status = log.status.databaseValue
        actualDurationMinutes = log.actualDurationMinutes
        difficultyRating = log.status == .skipped ? nil : log.difficultyRating
        fatigueRating = log.status == .skipped ? nil : log.fatigueRating
        painLevel = log.painLevel.databaseValue
        painNote = log.painNote
        skippedExercises = log.skippedExercises
        postWorkoutEnergyLevel = log.postWorkoutEnergyLevel
        reflectionNote = log.reflectionNote
        createdAt = log.createdAt
        updatedAt = log.updatedAt
    }

    var workoutLog: WorkoutLog {
        WorkoutLog(
            id: id,
            userId: userId,
            workoutResultId: workoutResultId,
            loggedAt: loggedAt,
            status: WorkoutCompletionStatus(databaseValue: status) ?? .completed,
            actualDurationMinutes: actualDurationMinutes,
            difficultyRating: difficultyRating,
            fatigueRating: fatigueRating,
            painLevel: WorkoutPainLevel(databaseValue: painLevel) ?? .none,
            painNote: painNote,
            skippedExercises: skippedExercises,
            postWorkoutEnergyLevel: postWorkoutEnergyLevel,
            reflectionNote: reflectionNote,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

private extension WorkoutCompletionStatus {
    init?(databaseValue: String) {
        switch databaseValue {
        case "completed":
            self = .completed
        case "partial":
            self = .partial
        case "skipped":
            self = .skipped
        default:
            return nil
        }
    }

    var databaseValue: String {
        switch self {
        case .completed:
            "completed"
        case .partial:
            "partial"
        case .skipped:
            "skipped"
        }
    }
}

private extension WorkoutPainLevel {
    init?(databaseValue: String) {
        switch databaseValue {
        case "none":
            self = .none
        case "mild":
            self = .mild
        case "moderate":
            self = .moderate
        case "sharp":
            self = .sharp
        default:
            return nil
        }
    }

    var databaseValue: String {
        switch self {
        case .none:
            "none"
        case .mild:
            "mild"
        case .moderate:
            "moderate"
        case .sharp:
            "sharp"
        }
    }
}
