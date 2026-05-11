import Foundation

struct DietCoachResult: Identifiable, Codable, Equatable {
    var id: UUID
    var userId: UUID
    var resultDate: Date
    var insights: [DietCoachInsight]
    var model: String
    var contextKey: String?
    var createdAt: Date
}

struct DietCoachInsight: Identifiable, Codable, Equatable {
    enum Tone: String, Codable {
        case steady
        case attention
        case positive
    }

    var id: UUID
    var title: String
    var summary: String
    var action: String
    var systemImage: String
    var tone: Tone

    init(
        id: UUID = UUID(),
        title: String,
        summary: String,
        action: String,
        systemImage: String,
        tone: Tone
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.action = action
        self.systemImage = systemImage
        self.tone = tone
    }
}

struct WorkoutCoachResult: Identifiable, Codable, Equatable {
    var id: UUID
    var userId: UUID
    var resultDate: Date
    var checkInId: UUID?
    var plan: WorkoutPlan
    var model: String
    var contextKey: String?
    var createdAt: Date
}

struct WorkoutPlan: Codable, Equatable {
    var title: String
    var focusArea: String
    var estimatedDurationMinutes: Int
    var intensityTarget: String
    var reason: String
    var summary: String
    var action: String
    var warmup: [String]
    var exercises: [WorkoutExercise]
    var cooldown: [String]
    var postWorkoutCheckInQuestions: [String]
    var systemImage: String

    init(
        title: String,
        focusArea: String,
        estimatedDurationMinutes: Int,
        intensityTarget: String,
        reason: String,
        summary: String,
        action: String,
        warmup: [String],
        exercises: [WorkoutExercise],
        cooldown: [String],
        postWorkoutCheckInQuestions: [String] = Self.defaultPostWorkoutQuestions,
        systemImage: String
    ) {
        self.title = title
        self.focusArea = focusArea
        self.estimatedDurationMinutes = estimatedDurationMinutes
        self.intensityTarget = intensityTarget
        self.reason = reason
        self.summary = summary
        self.action = action
        self.warmup = warmup
        self.exercises = exercises
        self.cooldown = cooldown
        self.postWorkoutCheckInQuestions = postWorkoutCheckInQuestions
        self.systemImage = systemImage
    }

    enum CodingKeys: String, CodingKey {
        case title
        case focusArea
        case estimatedDurationMinutes
        case intensityTarget
        case reason
        case summary
        case action
        case warmup
        case exercises
        case cooldown
        case postWorkoutCheckInQuestions
        case systemImage
        case mainWork
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = try container.decode(String.self, forKey: .title)
        summary = try container.decode(String.self, forKey: .summary)
        action = try container.decode(String.self, forKey: .action)
        systemImage = try container.decode(String.self, forKey: .systemImage)
        focusArea = try container.decodeIfPresent(String.self, forKey: .focusArea) ?? "Full body"
        estimatedDurationMinutes = try container.decodeIfPresent(Int.self, forKey: .estimatedDurationMinutes) ?? 30
        intensityTarget = try container.decodeIfPresent(String.self, forKey: .intensityTarget) ?? "Moderate"
        reason = try container.decodeIfPresent(String.self, forKey: .reason) ?? summary
        warmup = try Self.decodeStringList(from: container, key: .warmup)
        cooldown = try Self.decodeStringList(from: container, key: .cooldown)

        if let decodedExercises = try container.decodeIfPresent([WorkoutExercise].self, forKey: .exercises), !decodedExercises.isEmpty {
            exercises = decodedExercises
        } else {
            let mainWork = try container.decodeIfPresent(String.self, forKey: .mainWork) ?? action
            exercises = [
                WorkoutExercise(
                    name: "Main work",
                    sets: "As written",
                    repsOrTime: mainWork,
                    rest: "Rest as needed",
                    formCue: "Move with control and stop before form breaks.",
                    easierOption: "Reduce the range of motion or pace.",
                    harderOption: "Add a small amount of time only if form stays clean.",
                    painSafeOption: "Switch to gentle mobility if discomfort appears."
                )
            ]
        }

        postWorkoutCheckInQuestions = try container.decodeIfPresent([String].self, forKey: .postWorkoutCheckInQuestions) ?? Self.defaultPostWorkoutQuestions
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(title, forKey: .title)
        try container.encode(focusArea, forKey: .focusArea)
        try container.encode(estimatedDurationMinutes, forKey: .estimatedDurationMinutes)
        try container.encode(intensityTarget, forKey: .intensityTarget)
        try container.encode(reason, forKey: .reason)
        try container.encode(summary, forKey: .summary)
        try container.encode(action, forKey: .action)
        try container.encode(warmup, forKey: .warmup)
        try container.encode(exercises, forKey: .exercises)
        try container.encode(cooldown, forKey: .cooldown)
        try container.encode(postWorkoutCheckInQuestions, forKey: .postWorkoutCheckInQuestions)
        try container.encode(systemImage, forKey: .systemImage)
    }

    private static func decodeStringList(from container: KeyedDecodingContainer<CodingKeys>, key: CodingKeys) throws -> [String] {
        if let values = try? container.decode([String].self, forKey: key) {
            return values
        }

        if let value = try container.decodeIfPresent(String.self, forKey: key), !value.isEmpty {
            return [value]
        }

        return []
    }

    static let defaultPostWorkoutQuestions = [
        "What did you complete?",
        "How hard did it feel?",
        "Any discomfort or pain?",
        "How is your energy later today?"
    ]
}

struct WorkoutExercise: Codable, Equatable, Identifiable {
    var name: String
    var sets: String
    var repsOrTime: String
    var rest: String
    var formCue: String
    var easierOption: String
    var harderOption: String
    var painSafeOption: String

    var id: String {
        [name, sets, repsOrTime].joined(separator: "-")
    }
}
