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
    var createdAt: Date
}

struct WorkoutPlan: Codable, Equatable {
    var title: String
    var summary: String
    var action: String
    var warmup: String
    var mainWork: String
    var cooldown: String
    var systemImage: String
}
