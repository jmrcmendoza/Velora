import Foundation

struct HealthSnapshot: Codable, Equatable {
    var date: Date
    var steps: Int
    var activeEnergyKcal: Double
    var exerciseMinutes: Int
    var sleepHours: Double?
    var bodyMassKg: Double?
    var dietaryTotals: DietaryTotals

    static let placeholder = HealthSnapshot(
        date: .now,
        steps: 6420,
        activeEnergyKcal: 418,
        exerciseMinutes: 24,
        sleepHours: 7.1,
        bodyMassKg: nil,
        dietaryTotals: DietaryTotals(caloriesKcal: 1280, proteinG: 82, carbsG: 146, fatG: 38)
    )
}

struct DietaryTotals: Codable, Equatable {
    var caloriesKcal: Double
    var proteinG: Double
    var carbsG: Double
    var fatG: Double

    static let zero = DietaryTotals(caloriesKcal: 0, proteinG: 0, carbsG: 0, fatG: 0)
}
