import Foundation

struct CheckIn: Identifiable, Codable, Equatable {
    var id: UUID
    var userId: UUID
    var checkedInAt: Date
    var energyLevel: Int
    var hungerLevel: Int
    var stressLevel: Int
    var sorenessLevel: Int
    var availableMinutes: Int
    var notes: String
}

extension CheckIn {
    static func draft(for userId: UUID) -> CheckIn {
        CheckIn(
            id: UUID(),
            userId: userId,
            checkedInAt: .now,
            energyLevel: 3,
            hungerLevel: 3,
            stressLevel: 2,
            sorenessLevel: 1,
            availableMinutes: 30,
            notes: ""
        )
    }

    var summaryText: String {
        "Energy \(energyLevel)/5, soreness \(sorenessLevel)/5, \(availableMinutes) min available"
    }
}
