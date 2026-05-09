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

struct WorkoutMemoryEntry: Codable, Equatable, Identifiable {
    var log: WorkoutLog
    var workoutResult: WorkoutCoachResult

    var id: UUID { log.id }
}

struct WorkoutMemorySummary: Codable, Equatable {
    var recentCount: Int
    var completedCount: Int
    var partialCount: Int
    var skippedCount: Int
    var highFatigueOrDifficulty: Bool
    var painFlag: WorkoutPainLevel?
    var repeatedSkippedExercises: [String]
    var repeatedFocusAreas: [String]
    var recommendation: WorkoutProgressionRecommendation
    var coachNote: String

    static let empty = WorkoutMemorySummary(
        recentCount: 0,
        completedCount: 0,
        partialCount: 0,
        skippedCount: 0,
        highFatigueOrDifficulty: false,
        painFlag: nil,
        repeatedSkippedExercises: [],
        repeatedFocusAreas: [],
        recommendation: .maintain,
        coachNote: "No logged workout history yet, so keep progression steady and conservative."
    )

    init(entries: [WorkoutMemoryEntry]) {
        let recent = Array(entries.sorted { $0.log.loggedAt > $1.log.loggedAt }.prefix(7))
        recentCount = recent.count
        completedCount = recent.filter { $0.log.status == .completed }.count
        partialCount = recent.filter { $0.log.status == .partial }.count
        skippedCount = recent.filter { $0.log.status == .skipped }.count
        highFatigueOrDifficulty = recent.contains { entry in
            (entry.log.difficultyRating ?? 0) >= 8 || (entry.log.fatigueRating ?? 0) >= 8
        }
        painFlag = Self.highestPainLevel(in: recent.map(\.log.painLevel))
        repeatedSkippedExercises = Self.repeatedValues(recent.flatMap(\.log.skippedExercises))
        repeatedFocusAreas = Self.repeatedValues(recent.map(\.workoutResult.plan.focusArea))
        recommendation = Self.recommendation(for: recent, repeatedSkippedExercises: repeatedSkippedExercises)
        coachNote = Self.coachNote(
            recommendation: recommendation,
            recent: recent,
            painFlag: painFlag,
            repeatedSkippedExercises: repeatedSkippedExercises
        )
    }

    private init(
        recentCount: Int,
        completedCount: Int,
        partialCount: Int,
        skippedCount: Int,
        highFatigueOrDifficulty: Bool,
        painFlag: WorkoutPainLevel?,
        repeatedSkippedExercises: [String],
        repeatedFocusAreas: [String],
        recommendation: WorkoutProgressionRecommendation,
        coachNote: String
    ) {
        self.recentCount = recentCount
        self.completedCount = completedCount
        self.partialCount = partialCount
        self.skippedCount = skippedCount
        self.highFatigueOrDifficulty = highFatigueOrDifficulty
        self.painFlag = painFlag
        self.repeatedSkippedExercises = repeatedSkippedExercises
        self.repeatedFocusAreas = repeatedFocusAreas
        self.recommendation = recommendation
        self.coachNote = coachNote
    }

    private static func recommendation(
        for recent: [WorkoutMemoryEntry],
        repeatedSkippedExercises: [String]
    ) -> WorkoutProgressionRecommendation {
        guard !recent.isEmpty else {
            return .maintain
        }

        if recent.contains(where: { $0.log.painLevel == .moderate || $0.log.painLevel == .sharp }) {
            return .reduce
        }

        let skippedCount = recent.filter { $0.log.status == .skipped }.count
        if skippedCount >= 2 || !repeatedSkippedExercises.isEmpty {
            return .reduce
        }

        let latest = recent.prefix(3)
        if latest.contains(where: { entry in
            entry.log.status == .partial ||
                (entry.log.difficultyRating ?? 0) >= 8 ||
                (entry.log.fatigueRating ?? 0) >= 8
        }) {
            return .maintain
        }

        let cleanCompletions = latest.filter { entry in
            entry.log.status == .completed &&
                entry.log.painLevel == .none &&
                (entry.log.difficultyRating ?? 10) <= 6 &&
                (entry.log.fatigueRating ?? 10) <= 6 &&
                entry.log.skippedExercises.isEmpty
        }

        return cleanCompletions.count >= 2 ? .progress : .maintain
    }

    private static func highestPainLevel(in levels: [WorkoutPainLevel]) -> WorkoutPainLevel? {
        if levels.contains(.sharp) { return .sharp }
        if levels.contains(.moderate) { return .moderate }
        if levels.contains(.mild) { return .mild }
        return nil
    }

    private static func repeatedValues(_ values: [String]) -> [String] {
        let normalized = values
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let counts = Dictionary(grouping: normalized, by: { $0.lowercased() })
        return counts
            .filter { $0.value.count >= 2 }
            .map { $0.value[0] }
            .sorted()
    }

    private static func coachNote(
        recommendation: WorkoutProgressionRecommendation,
        recent: [WorkoutMemoryEntry],
        painFlag: WorkoutPainLevel?,
        repeatedSkippedExercises: [String]
    ) -> String {
        switch recommendation {
        case .progress:
            return "Recent logs were completed with manageable effort and no pain, so only a small progression is appropriate."
        case .reduce:
            if let painFlag {
                return "Recent logs include \(painFlag.rawValue.lowercased()) pain, so today should reduce volume and keep pain-safe options close."
            }
            if let skipped = repeatedSkippedExercises.first {
                return "\(skipped) has been skipped repeatedly, so today should avoid punishing volume and offer a simpler substitute."
            }
            return "Recent logs show skipped or difficult work, so today should reduce pressure and rebuild momentum."
        case .maintain:
            if recent.isEmpty {
                return Self.empty.coachNote
            }
            return "Recent workout feedback does not call for a jump, so maintain the structure and prioritize clean reps."
        }
    }
}

enum WorkoutProgressionRecommendation: String, Codable {
    case progress
    case maintain
    case reduce
}
