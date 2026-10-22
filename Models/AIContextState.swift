import CryptoKit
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

struct CoachMemorySummary: Codable, Equatable {
    var summary: String
    var nutritionPatterns: NutritionMemoryPatterns
    var movementPatterns: MovementMemoryPatterns
    var readinessPatterns: ReadinessMemoryPatterns
    var safetyFlags: [String]
    var memoryKey: String

    enum CodingKeys: String, CodingKey {
        case summary
        case nutritionPatterns = "nutrition_patterns"
        case movementPatterns = "movement_patterns"
        case readinessPatterns = "readiness_patterns"
        case safetyFlags = "safety_flags"
        case memoryKey = "memory_key"
    }

    static let empty = CoachMemorySummary(
        summary: "No progress memory yet. Use today's profile, Health data, meals, and check-in as the source of truth.",
        nutritionPatterns: .empty,
        movementPatterns: .empty,
        readinessPatterns: .empty,
        safetyFlags: [],
        memoryKey: "empty"
    )

    static func make(
        meals: [MealRecord],
        healthSnapshot: HealthSnapshot,
        healthTrends: HealthTrendSummary,
        latestCheckIn: CheckIn?,
        workoutMemory: WorkoutMemorySummary
    ) -> CoachMemorySummary {
        let mealContext = MealAIContext(meals: meals)
        let nutrition = NutritionMemoryPatterns(meals: meals, mealContext: mealContext, healthSnapshot: healthSnapshot)
        let movement = MovementMemoryPatterns(healthSnapshot: healthSnapshot, healthTrends: healthTrends, workoutMemory: workoutMemory)
        let readiness = ReadinessMemoryPatterns(latestCheckIn: latestCheckIn, healthSnapshot: healthSnapshot)
        let flags = safetyFlags(from: workoutMemory, readiness: readiness, healthSnapshot: healthSnapshot)
        let summary = summaryText(nutrition: nutrition, movement: movement, readiness: readiness, safetyFlags: flags)
        let key = makeMemoryKey(
            summary: summary,
            nutrition: nutrition,
            movement: movement,
            readiness: readiness,
            safetyFlags: flags
        )

        return CoachMemorySummary(
            summary: summary,
            nutritionPatterns: nutrition,
            movementPatterns: movement,
            readinessPatterns: readiness,
            safetyFlags: flags,
            memoryKey: key
        )
    }

    var promptPayload: CoachMemoryPromptPayload {
        CoachMemoryPromptPayload(summary: self)
    }

    private static func summaryText(
        nutrition: NutritionMemoryPatterns,
        movement: MovementMemoryPatterns,
        readiness: ReadinessMemoryPatterns,
        safetyFlags: [String]
    ) -> String {
        var parts = [
            nutrition.note,
            movement.note,
            readiness.note
        ]

        if !safetyFlags.isEmpty {
            parts.append("Safety guardrails: \(safetyFlags.joined(separator: "; ")).")
        }

        return parts.joined(separator: " ")
    }

    private static func safetyFlags(
        from workoutMemory: WorkoutMemorySummary,
        readiness: ReadinessMemoryPatterns,
        healthSnapshot: HealthSnapshot
    ) -> [String] {
        var flags: [String] = []

        if let painFlag = workoutMemory.painFlag, painFlag == .moderate || painFlag == .sharp {
            flags.append("recent \(painFlag.rawValue.lowercased()) workout pain")
        }

        if workoutMemory.highFatigueOrDifficulty {
            flags.append("recent workouts felt high fatigue or high difficulty")
        }

        if workoutMemory.skippedCount >= 2 {
            flags.append("multiple recent workouts were skipped")
        }

        if readiness.energyLevel <= 2 {
            flags.append("low current energy")
        }

        if readiness.sorenessLevel >= 4 {
            flags.append("high current soreness")
        }

        if let sleepHours = healthSnapshot.value(for: .sleep), sleepHours < 6 {
            flags.append("short recent sleep")
        }

        return Array(Set(flags)).sorted()
    }

    private static func makeMemoryKey(
        summary: String,
        nutrition: NutritionMemoryPatterns,
        movement: MovementMemoryPatterns,
        readiness: ReadinessMemoryPatterns,
        safetyFlags: [String]
    ) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let source = CoachMemoryKeySource(
            summary: summary,
            nutritionPatterns: nutrition,
            movementPatterns: movement,
            readinessPatterns: readiness,
            safetyFlags: safetyFlags
        )
        let data = (try? encoder.encode(source)) ?? Data(summary.utf8)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

struct NutritionMemoryPatterns: Codable, Equatable {
    var savedMealCount: Int
    var caloriesKcal: Double
    var proteinG: Double
    var fiberG: Double?
    var sugarG: Double?
    var saturatedFatG: Double?
    var sodiumMg: Double?
    var proteinPattern: String
    var mealConsistency: String
    var note: String

    enum CodingKeys: String, CodingKey {
        case savedMealCount = "saved_meal_count"
        case caloriesKcal = "calories_kcal"
        case proteinG = "protein_g"
        case fiberG = "fiber_g"
        case sugarG = "sugar_g"
        case saturatedFatG = "saturated_fat_g"
        case sodiumMg = "sodium_mg"
        case proteinPattern = "protein_pattern"
        case mealConsistency = "meal_consistency"
        case note
    }

    static let empty = NutritionMemoryPatterns(
        savedMealCount: 0,
        caloriesKcal: 0,
        proteinG: 0,
        fiberG: 0,
        sugarG: 0,
        saturatedFatG: 0,
        sodiumMg: 0,
        proteinPattern: "unknown",
        mealConsistency: "no saved meals today",
        note: "Nutrition memory is neutral until meals are saved."
    )

    init(
        savedMealCount: Int,
        caloriesKcal: Double,
        proteinG: Double,
        fiberG: Double? = nil,
        sugarG: Double? = nil,
        saturatedFatG: Double? = nil,
        sodiumMg: Double? = nil,
        proteinPattern: String,
        mealConsistency: String,
        note: String
    ) {
        self.savedMealCount = savedMealCount
        self.caloriesKcal = caloriesKcal
        self.proteinG = proteinG
        self.fiberG = fiberG
        self.sugarG = sugarG
        self.saturatedFatG = saturatedFatG
        self.sodiumMg = sodiumMg
        self.proteinPattern = proteinPattern
        self.mealConsistency = mealConsistency
        self.note = note
    }

    init(meals: [MealRecord], mealContext: MealAIContext, healthSnapshot: HealthSnapshot) {
        savedMealCount = mealContext.mealCount
        let totals = mealContext.mealCount > 0 ? mealContext.totals : healthSnapshot.dietaryTotals
        caloriesKcal = rounded(totals.caloriesKcal)
        proteinG = rounded(totals.proteinG)
        fiberG = savedMealCount > 0 ? rounded(totals.fiberG) : healthSnapshot.value(for: .fiber).map(rounded)
        sugarG = savedMealCount > 0 ? rounded(totals.sugarG) : healthSnapshot.value(for: .sugar).map(rounded)
        saturatedFatG = savedMealCount > 0 ? rounded(totals.saturatedFatG) : healthSnapshot.value(for: .saturatedFat).map(rounded)
        sodiumMg = savedMealCount > 0 ? rounded(totals.sodiumMg) : healthSnapshot.value(for: .sodium).map(rounded)

        if savedMealCount == 0 {
            mealConsistency = "no saved meals today"
        } else if savedMealCount == 1 {
            mealConsistency = "one saved meal today"
        } else {
            mealConsistency = "\(savedMealCount) saved meals today"
        }

        switch proteinG {
        case 80...:
            proteinPattern = "solid protein base"
        case 40..<80:
            proteinPattern = "moderate protein so far"
        default:
            proteinPattern = savedMealCount == 0 ? "unknown" : "protein is light so far"
        }
        if savedMealCount == 0 && healthSnapshot.value(for: .protein) == nil {
            proteinPattern = "unknown"
        }

        if savedMealCount == 0 {
            note = "No meals are saved in Velora today. Missing Health nutrition values are unknown, not zero intake; use only available synced fields and ask for a reviewed meal."
        } else {
            let mealWord = savedMealCount == 1 ? "meal" : "meals"
            note = "\(savedMealCount) saved \(mealWord) today with \(format(proteinG))g protein, \(format(totals.fiberG))g fiber, \(format(totals.sugarG))g sugar, \(format(totals.saturatedFatG))g saturated fat, and \(format(totals.sodiumMg))mg sodium; \(proteinPattern)."
        }
    }
}

struct MovementMemoryPatterns: Codable, Equatable {
    var stepsToday: Int
    var exerciseMinutesToday: Int
    var averageSteps7Days: Int
    var averageExerciseMinutes7Days: Int
    var workoutRecommendation: String
    var completedWorkoutCount: Int
    var skippedWorkoutCount: Int
    var note: String

    enum CodingKeys: String, CodingKey {
        case stepsToday = "steps_today"
        case exerciseMinutesToday = "exercise_minutes_today"
        case averageSteps7Days = "average_steps_7_days"
        case averageExerciseMinutes7Days = "average_exercise_minutes_7_days"
        case workoutRecommendation = "workout_recommendation"
        case completedWorkoutCount = "completed_workout_count"
        case skippedWorkoutCount = "skipped_workout_count"
        case note
    }

    static let empty = MovementMemoryPatterns(
        stepsToday: 0,
        exerciseMinutesToday: 0,
        averageSteps7Days: 0,
        averageExerciseMinutes7Days: 0,
        workoutRecommendation: "maintain",
        completedWorkoutCount: 0,
        skippedWorkoutCount: 0,
        note: "Movement memory is neutral until activity or workout feedback is available."
    )

    init(
        stepsToday: Int,
        exerciseMinutesToday: Int,
        averageSteps7Days: Int,
        averageExerciseMinutes7Days: Int,
        workoutRecommendation: String,
        completedWorkoutCount: Int,
        skippedWorkoutCount: Int,
        note: String
    ) {
        self.stepsToday = stepsToday
        self.exerciseMinutesToday = exerciseMinutesToday
        self.averageSteps7Days = averageSteps7Days
        self.averageExerciseMinutes7Days = averageExerciseMinutes7Days
        self.workoutRecommendation = workoutRecommendation
        self.completedWorkoutCount = completedWorkoutCount
        self.skippedWorkoutCount = skippedWorkoutCount
        self.note = note
    }

    init(healthSnapshot: HealthSnapshot, healthTrends: HealthTrendSummary, workoutMemory: WorkoutMemorySummary) {
        stepsToday = healthSnapshot.steps
        exerciseMinutesToday = healthSnapshot.exerciseMinutes
        averageSteps7Days = Self.average(healthTrends.steps.suffix(7).map(\.value))
        averageExerciseMinutes7Days = Self.average(healthTrends.exercise.suffix(7).map(\.value))
        workoutRecommendation = workoutMemory.recommendation.rawValue
        completedWorkoutCount = workoutMemory.completedCount
        skippedWorkoutCount = workoutMemory.skippedCount

        let stepText = healthSnapshot.value(for: .steps).map { "\(Int($0).formatted()) synced steps" } ?? "no synced step data"
        let exerciseText = healthSnapshot.value(for: .exercise).map { "\(Int($0)) synced exercise minutes" } ?? "no synced exercise-time data"
        var trendParts: [String] = []
        let stepDays = healthTrends.steps.suffix(7).count
        let exerciseDays = healthTrends.exercise.suffix(7).count
        if stepDays > 0 { trendParts.append("Step average is \(averageSteps7Days.formatted()) across \(stepDays) observed days.") }
        if exerciseDays > 0 { trendParts.append("Exercise average is \(averageExerciseMinutes7Days) minutes across \(exerciseDays) observed days.") }
        let trendText = trendParts.isEmpty ? "Recent activity trend is unavailable." : trendParts.joined(separator: " ")
        note = "Today has \(stepText) and \(exerciseText). \(trendText) Missing days are unknown, not inactive. Workout memory recommends \(workoutRecommendation)."
    }

    private static func average(_ values: [Double]) -> Int {
        guard !values.isEmpty else {
            return 0
        }

        return Int((values.reduce(0, +) / Double(values.count)).rounded())
    }
}

struct ReadinessMemoryPatterns: Codable, Equatable {
    var energyLevel: Int
    var hungerLevel: Int
    var stressLevel: Int
    var sorenessLevel: Int
    var availableMinutes: Int
    var sleepHours: Double?
    var note: String

    enum CodingKeys: String, CodingKey {
        case energyLevel = "energy_level"
        case hungerLevel = "hunger_level"
        case stressLevel = "stress_level"
        case sorenessLevel = "soreness_level"
        case availableMinutes = "available_minutes"
        case sleepHours = "sleep_hours"
        case note
    }

    static let empty = ReadinessMemoryPatterns(
        energyLevel: 3,
        hungerLevel: 3,
        stressLevel: 2,
        sorenessLevel: 1,
        availableMinutes: 30,
        sleepHours: nil,
        note: "Readiness memory is neutral until a check-in is saved."
    )

    init(
        energyLevel: Int,
        hungerLevel: Int,
        stressLevel: Int,
        sorenessLevel: Int,
        availableMinutes: Int,
        sleepHours: Double?,
        note: String
    ) {
        self.energyLevel = energyLevel
        self.hungerLevel = hungerLevel
        self.stressLevel = stressLevel
        self.sorenessLevel = sorenessLevel
        self.availableMinutes = availableMinutes
        self.sleepHours = sleepHours
        self.note = note
    }

    init(latestCheckIn: CheckIn?, healthSnapshot: HealthSnapshot) {
        energyLevel = latestCheckIn?.energyLevel ?? Self.empty.energyLevel
        hungerLevel = latestCheckIn?.hungerLevel ?? Self.empty.hungerLevel
        stressLevel = latestCheckIn?.stressLevel ?? Self.empty.stressLevel
        sorenessLevel = latestCheckIn?.sorenessLevel ?? Self.empty.sorenessLevel
        availableMinutes = latestCheckIn?.availableMinutes ?? Self.empty.availableMinutes
        sleepHours = healthSnapshot.value(for: .sleep)

        let sleepText = sleepHours.map { "\(format($0))h sleep" } ?? "no synced sleep"
        if latestCheckIn == nil {
            note = "No check-in is saved yet; use \(sleepText) and current Health data conservatively."
        } else {
            note = "Latest readiness: energy \(energyLevel)/5, hunger \(hungerLevel)/5, stress \(stressLevel)/5, soreness \(sorenessLevel)/5, \(availableMinutes) minutes available, \(sleepText)."
        }
    }
}

struct CoachMemoryPromptPayload: Codable, Equatable {
    var summary: String
    var nutritionPatterns: NutritionMemoryPatterns
    var movementPatterns: MovementMemoryPatterns
    var readinessPatterns: ReadinessMemoryPatterns
    var safetyFlags: [String]
    var memoryKey: String

    enum CodingKeys: String, CodingKey {
        case summary
        case nutritionPatterns
        case movementPatterns
        case readinessPatterns
        case safetyFlags
        case memoryKey
    }

    init(summary: CoachMemorySummary) {
        self.summary = summary.summary
        nutritionPatterns = summary.nutritionPatterns
        movementPatterns = summary.movementPatterns
        readinessPatterns = summary.readinessPatterns
        safetyFlags = summary.safetyFlags
        memoryKey = summary.memoryKey
    }
}

private struct CoachMemoryKeySource: Codable {
    var summary: String
    var nutritionPatterns: NutritionMemoryPatterns
    var movementPatterns: MovementMemoryPatterns
    var readinessPatterns: ReadinessMemoryPatterns
    var safetyFlags: [String]

    enum CodingKeys: String, CodingKey {
        case summary
        case nutritionPatterns = "nutrition_patterns"
        case movementPatterns = "movement_patterns"
        case readinessPatterns = "readiness_patterns"
        case safetyFlags = "safety_flags"
    }
}

private func rounded(_ value: Double) -> Double {
    (value * 10).rounded() / 10
}

private func format(_ value: Double) -> String {
    value.formatted(.number.grouping(.never).precision(.fractionLength(0...1)))
}
