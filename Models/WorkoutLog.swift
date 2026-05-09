import Foundation

struct WorkoutLog: Identifiable, Codable, Equatable {
    var id: UUID
    var userId: UUID
    var workoutResultId: UUID
    var loggedAt: Date
    var status: WorkoutCompletionStatus
    var actualDurationMinutes: Int
    var difficultyRating: Int?
    var fatigueRating: Int?
    var painLevel: WorkoutPainLevel
    var painNote: String
    var skippedExercises: [String]
    var postWorkoutEnergyLevel: Int?
    var reflectionNote: String
    var createdAt: Date?
    var updatedAt: Date?

    init(
        id: UUID = UUID(),
        userId: UUID,
        workoutResultId: UUID,
        loggedAt: Date = .now,
        status: WorkoutCompletionStatus,
        actualDurationMinutes: Int,
        difficultyRating: Int?,
        fatigueRating: Int?,
        painLevel: WorkoutPainLevel,
        painNote: String,
        skippedExercises: [String],
        postWorkoutEnergyLevel: Int?,
        reflectionNote: String,
        createdAt: Date? = nil,
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.userId = userId
        self.workoutResultId = workoutResultId
        self.loggedAt = loggedAt
        self.status = status
        self.actualDurationMinutes = Self.clampedDuration(actualDurationMinutes)
        self.difficultyRating = difficultyRating.map(Self.clampedTenPointRating)
        self.fatigueRating = fatigueRating.map(Self.clampedTenPointRating)
        self.painLevel = painLevel
        self.painNote = painNote
        self.skippedExercises = skippedExercises
        self.postWorkoutEnergyLevel = postWorkoutEnergyLevel.map(Self.clampedEnergyLevel)
        self.reflectionNote = reflectionNote
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    static func clampedDuration(_ value: Int) -> Int {
        min(max(value, 0), 240)
    }

    static func clampedTenPointRating(_ value: Int) -> Int {
        min(max(value, 1), 10)
    }

    static func clampedEnergyLevel(_ value: Int) -> Int {
        min(max(value, 1), 5)
    }
}

enum WorkoutCompletionStatus: String, CaseIterable, Codable, Identifiable {
    case completed = "Completed"
    case partial = "Partial"
    case skipped = "Skipped"

    var id: String { rawValue }

    var summaryText: String {
        switch self {
        case .completed:
            "Completed"
        case .partial:
            "Partially completed"
        case .skipped:
            "Skipped"
        }
    }
}

enum WorkoutPainLevel: String, CaseIterable, Codable, Identifiable {
    case none = "None"
    case mild = "Mild"
    case moderate = "Moderate"
    case sharp = "Sharp"

    var id: String { rawValue }
}

struct WorkoutLogSummary {
    var title: String
    var message: String
    var nextStep: String

    static func make(for log: WorkoutLog) -> WorkoutLogSummary {
        if log.status == .skipped {
            return WorkoutLogSummary(
                title: "Restart gently",
                message: "Workout skipped. No catch-up volume needed.",
                nextStep: "Next time, restart with a manageable session and rebuild momentum."
            )
        }

        if log.painLevel == .sharp || log.painLevel == .moderate {
            return WorkoutLogSummary(
                title: "Reduce next time",
                message: "Pain was reported, so the priority is protecting form and comfort.",
                nextStep: "Use easier or pain-safe options next session, and stop if symptoms return."
            )
        }

        let difficulty = log.difficultyRating ?? 5
        let fatigue = log.fatigueRating ?? 5

        if log.status == .completed && difficulty <= 6 && fatigue <= 6 && log.painLevel == .none {
            return WorkoutLogSummary(
                title: "Stable session",
                message: "You completed the work with manageable effort and no pain.",
                nextStep: "Maintain this structure; progression can wait until this stays consistent."
            )
        }

        if difficulty >= 8 || fatigue >= 8 || log.status == .partial {
            return WorkoutLogSummary(
                title: "Maintain or reduce",
                message: "The session asked for a lot today.",
                nextStep: "Keep the next workout steady, or reduce volume if fatigue lingers."
            )
        }

        return WorkoutLogSummary(
            title: "Good data point",
            message: "This gives Velora a clearer picture of how the workout landed.",
            nextStep: "Keep choosing clean reps and stop before form breaks."
        )
    }
}
