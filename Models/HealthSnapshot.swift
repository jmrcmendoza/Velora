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

struct HealthMetricTrendPoint: Codable, Equatable, Identifiable {
    var date: Date
    var value: Double

    var id: Date {
        date
    }
}

struct HealthTrendSummary: Codable, Equatable {
    var steps: [HealthMetricTrendPoint]
    var activeEnergy: [HealthMetricTrendPoint]
    var exercise: [HealthMetricTrendPoint]
    var sleep: [HealthMetricTrendPoint]

    static let placeholder = HealthTrendSummary(
        steps: Self.points(start: 4200, values: [0, 180, 420, 360, 820, 760, 940, 1200, 1080, 1360, 1580, 1420, 1660, 1960, 1810, 2100, 2360, 2200, 2480, 2700, 2520, 2860, 3140, 2980, 3360, 3520, 3720, 3960, 4140, 4420]),
        activeEnergy: Self.points(start: 260, values: [0, 12, 24, 18, 48, 42, 58, 72, 64, 86, 92, 78, 98, 116, 104, 126, 138, 124, 146, 158, 142, 166, 178, 160, 186, 196, 206, 222, 234, 248]),
        exercise: Self.points(start: 10, values: [0, 2, 4, 3, 7, 6, 9, 11, 8, 13, 14, 11, 16, 18, 14, 20, 22, 18, 24, 25, 21, 27, 29, 23, 31, 33, 30, 35, 37, 39]),
        sleep: Self.points(start: 6.2, values: [0, 0.2, 0.4, 0.1, 0.5, 0.3, 0.7, 0.6, 0.8, 0.5, 0.9, 0.6, 1.0, 0.8, 1.1, 0.7, 1.2, 0.9, 1.3, 1.0, 1.1, 1.4, 1.0, 1.5, 1.2, 1.4, 1.3, 1.6, 1.4, 1.7])
    )

    private static func points(start: Double, values: [Double], calendar: Calendar = .current) -> [HealthMetricTrendPoint] {
        let today = calendar.startOfDay(for: .now)
        return values.enumerated().map { index, value in
            HealthMetricTrendPoint(
                date: calendar.date(byAdding: .day, value: index - values.count + 1, to: today) ?? today,
                value: start + value
            )
        }
    }
}
