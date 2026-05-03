import Foundation

struct CoachCard: Identifiable, Codable, Equatable {
    var id: UUID
    var type: CoachCardType
    var title: String
    var summary: String
    var action: String
    var whyThisToday: String
    var confidence: Double

    static let placeholderCards = [
        CoachCard(
            id: UUID(),
            type: .food,
            title: "Keep dinner protein-forward",
            summary: "You have a solid base today. A balanced dinner can help keep energy steady.",
            action: "Aim for a clear protein source plus vegetables.",
            whyThisToday: "Your logged meals are moderate in calories and a bit lighter on protein.",
            confidence: 0.72
        ),
        CoachCard(
            id: UUID(),
            type: .workout,
            title: "A short lift or brisk walk fits today",
            summary: "Your activity is moving well without needing an intense session.",
            action: "Choose 25 minutes of strength work or a brisk walk.",
            whyThisToday: "Steps are trending well and sleep looks adequate.",
            confidence: 0.68
        )
    ]
}

enum CoachCardType: String, Codable {
    case food
    case workout
    case lifestyle
}

