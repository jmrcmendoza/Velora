import Foundation

struct AIContextState: Codable, Equatable {
    var userId: UUID
    var profileSummary: String
    var latestImportantNotes: [String]
    var last7DaysSummary: String?
    var recentMealSummary: String?
    var lastCoachSnapshotId: UUID?
    var updatedAt: Date
}

