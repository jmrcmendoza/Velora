import Foundation

struct CoachSnapshot: Identifiable, Codable, Equatable {
    var id: UUID
    var userId: UUID
    var snapshotDate: Date
    var healthSnapshot: HealthSnapshot
    var cards: [CoachCard]
    var model: String
    var createdAt: Date
}
