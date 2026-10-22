import Foundation

struct HealthSnapshot: Codable, Equatable {
    var date: Date
    var steps: Int
    var activeEnergyKcal: Double
    var exerciseMinutes: Int
    var sleepHours: Double?
    var workouts: [WorkoutSummary]
    var bodyMassKg: Double?
    var dietaryTotals: DietaryTotals
    var metricAvailability: [String: HealthMetricAvailability]?

    enum CodingKeys: String, CodingKey {
        case date
        case steps
        case activeEnergyKcal
        case exerciseMinutes
        case sleepHours
        case workouts
        case bodyMassKg
        case dietaryTotals
        case metricAvailability
    }

    init(
        date: Date,
        steps: Int,
        activeEnergyKcal: Double,
        exerciseMinutes: Int,
        sleepHours: Double?,
        workouts: [WorkoutSummary] = [],
        bodyMassKg: Double?,
        dietaryTotals: DietaryTotals,
        metricAvailability: [String: HealthMetricAvailability]? = nil
    ) {
        self.date = date
        self.steps = steps
        self.activeEnergyKcal = activeEnergyKcal
        self.exerciseMinutes = exerciseMinutes
        self.sleepHours = sleepHours
        self.workouts = workouts
        self.bodyMassKg = bodyMassKg
        self.dietaryTotals = dietaryTotals
        self.metricAvailability = metricAvailability
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        date = try container.decode(Date.self, forKey: .date)
        steps = try container.decode(Int.self, forKey: .steps)
        activeEnergyKcal = try container.decode(Double.self, forKey: .activeEnergyKcal)
        exerciseMinutes = try container.decode(Int.self, forKey: .exerciseMinutes)
        sleepHours = try container.decodeIfPresent(Double.self, forKey: .sleepHours)
        workouts = try container.decodeIfPresent([WorkoutSummary].self, forKey: .workouts) ?? []
        bodyMassKg = try container.decodeIfPresent(Double.self, forKey: .bodyMassKg)
        dietaryTotals = try container.decode(DietaryTotals.self, forKey: .dietaryTotals)
        metricAvailability = try container.decodeIfPresent([String: HealthMetricAvailability].self, forKey: .metricAvailability)
    }

    func availability(for metric: HealthMetric) -> HealthMetricAvailability {
        if let availability = metricAvailability?[metric.rawValue] { return availability }
        // Older snapshots did not preserve whether a zero came from a query.
        if metric == .workouts { return workouts.isEmpty ? .noData : .available }
        return rawValue(for: metric).map { $0 > 0 ? .available : .noData } ?? .noData
    }

    func value(for metric: HealthMetric) -> Double? {
        availability(for: metric).isAvailable ? rawValue(for: metric) : nil
    }

    private func rawValue(for metric: HealthMetric) -> Double? {
        switch metric {
        case .steps: Double(steps)
        case .activeEnergy: activeEnergyKcal
        case .exercise: Double(exerciseMinutes)
        case .sleep: sleepHours
        case .bodyMass: bodyMassKg
        case .workouts: Double(workouts.count)
        case .calories: dietaryTotals.caloriesKcal
        case .protein: dietaryTotals.proteinG
        case .carbs: dietaryTotals.carbsG
        case .fat: dietaryTotals.fatG
        case .fiber: dietaryTotals.fiberG
        case .sugar: dietaryTotals.sugarG
        case .saturatedFat: dietaryTotals.saturatedFatG
        case .sodium: dietaryTotals.sodiumMg
        }
    }

    static func empty(at date: Date = .now) -> HealthSnapshot {
        HealthSnapshot(date: date, steps: 0, activeEnergyKcal: 0, exerciseMinutes: 0,
                       sleepHours: nil, bodyMassKg: nil, dietaryTotals: .zero,
                       metricAvailability: Dictionary(uniqueKeysWithValues: HealthMetric.allCases.map { ($0.rawValue, .noData) }))
    }

    static let placeholder = HealthSnapshot(
        date: .now,
        steps: 6420,
        activeEnergyKcal: 418,
        exerciseMinutes: 24,
        sleepHours: 7.1,
        workouts: [
            WorkoutSummary(
                id: UUID().uuidString,
                startedAt: .now.addingTimeInterval(-3600),
                endedAt: .now.addingTimeInterval(-1800),
                activityName: "Strength Training",
                durationMinutes: 30,
                activeEnergyKcal: 180
            )
        ],
        bodyMassKg: nil,
        dietaryTotals: DietaryTotals(
            caloriesKcal: 1280,
            proteinG: 82,
            carbsG: 146,
            fatG: 38,
            fiberG: 18,
            sugarG: 42,
            saturatedFatG: 11,
            sodiumMg: 1560
        )
    )
}

struct WorkoutSummary: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var startedAt: Date
    var endedAt: Date
    var activityName: String
    var durationMinutes: Int
    var activeEnergyKcal: Double?
}

struct DietaryTotals: Codable, Equatable {
    var caloriesKcal: Double
    var proteinG: Double
    var carbsG: Double
    var fatG: Double
    var fiberG: Double
    var sugarG: Double
    var saturatedFatG: Double
    var sodiumMg: Double

    enum CodingKeys: String, CodingKey {
        case caloriesKcal
        case proteinG
        case carbsG
        case fatG
        case fiberG
        case sugarG
        case saturatedFatG
        case sodiumMg
    }

    init(
        caloriesKcal: Double,
        proteinG: Double,
        carbsG: Double,
        fatG: Double,
        fiberG: Double = 0,
        sugarG: Double = 0,
        saturatedFatG: Double = 0,
        sodiumMg: Double = 0
    ) {
        self.caloriesKcal = caloriesKcal
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
        self.fiberG = fiberG
        self.sugarG = sugarG
        self.saturatedFatG = saturatedFatG
        self.sodiumMg = sodiumMg
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        caloriesKcal = try container.decode(Double.self, forKey: .caloriesKcal)
        proteinG = try container.decode(Double.self, forKey: .proteinG)
        carbsG = try container.decode(Double.self, forKey: .carbsG)
        fatG = try container.decode(Double.self, forKey: .fatG)
        fiberG = try container.decodeIfPresent(Double.self, forKey: .fiberG) ?? 0
        sugarG = try container.decodeIfPresent(Double.self, forKey: .sugarG) ?? 0
        saturatedFatG = try container.decodeIfPresent(Double.self, forKey: .saturatedFatG) ?? 0
        sodiumMg = try container.decodeIfPresent(Double.self, forKey: .sodiumMg) ?? 0
    }

    static let zero = DietaryTotals(caloriesKcal: 0, proteinG: 0, carbsG: 0, fatG: 0)
}

struct HealthMetricTrendPoint: Codable, Equatable, Identifiable, Sendable {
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
    var metricAvailability: [String: HealthMetricAvailability]? = nil

    static let empty = HealthTrendSummary(steps: [], activeEnergy: [], exercise: [], sleep: [])

    func availability(for metric: HealthMetric) -> HealthMetricAvailability {
        if let availability = metricAvailability?[metric.rawValue] { return availability }
        let points: [HealthMetricTrendPoint]
        switch metric {
        case .steps: points = steps
        case .activeEnergy: points = activeEnergy
        case .exercise: points = exercise
        case .sleep: points = sleep
        default: return .noData
        }
        return points.isEmpty ? .noData : .available
    }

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
