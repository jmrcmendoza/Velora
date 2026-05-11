import Foundation

struct CoachSnapshot: Identifiable, Codable, Equatable {
    var id: UUID
    var userId: UUID
    var snapshotDate: Date
    var healthSnapshot: HealthSnapshot
    var cards: [CoachCard]
    var model: String
    var coachMemoryKey: String?
    var createdAt: Date
}

struct CoachGeneration: Codable, Equatable {
    var cards: [CoachCard]
    var model: String
}
