import Foundation
import Supabase

final class EdgeCoachingResultService: CoachingResultGenerating {
    private let client: SupabaseClient
    private let calendar: Calendar

    init(supabaseService: SupabaseService, calendar: Calendar = .current) {
        client = supabaseService.client
        self.calendar = calendar
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func generateDietResult(
        userId: UUID,
        profile: UserProfile,
        healthSnapshot: HealthSnapshot,
        meals: [MealRecord],
        latestCheckIn: CheckIn?,
        coachMemory: CoachMemorySummary?
    ) async throws -> DietCoachResult {
        let mealContext = MealAIContext(meals: meals)
        let request = DietCoachRequest(
            profile: ProfilePayload(profile: profile),
            healthSnapshot: HealthSnapshotPayload(snapshot: healthSnapshot),
            mealContext: MealContextPayload(context: mealContext),
            latestCheckIn: latestCheckIn,
            coachMemory: (coachMemory ?? .empty).promptPayload
        )

        let response: DietCoachResponse = try await client.functions.invoke(
            "diet-coach",
            options: FunctionInvokeOptions(body: request)
        )

        return DietCoachResult(
            id: UUID(),
            userId: userId,
            resultDate: calendar.startOfDay(for: .now),
            insights: response.insights,
            model: response.model,
            contextKey: mealContext.contextKey,
            createdAt: .now
        )
    }

    func generateWorkoutResult(
        userId: UUID,
        profile: UserProfile,
        healthSnapshot: HealthSnapshot,
        latestCheckIn: CheckIn,
        workoutMemory: WorkoutMemorySummary?,
        coachMemory: CoachMemorySummary?
    ) async throws -> WorkoutCoachResult {
        let request = WorkoutCoachRequest(
            profile: ProfilePayload(profile: profile),
            healthSnapshot: HealthSnapshotPayload(snapshot: healthSnapshot),
            latestCheckIn: latestCheckIn,
            workoutMemory: WorkoutMemoryPayload(workoutMemory ?? .empty),
            coachMemory: (coachMemory ?? .empty).promptPayload
        )

        let response: WorkoutCoachResponse = try await client.functions.invoke(
            "workout-coach",
            options: FunctionInvokeOptions(body: request)
        )

        return WorkoutCoachResult(
            id: UUID(),
            userId: userId,
            resultDate: calendar.startOfDay(for: .now),
            checkInId: latestCheckIn.id,
            plan: response.plan,
            model: response.model,
            contextKey: nil,
            createdAt: .now
        )
    }
}

private struct DietCoachRequest: Encodable {
    var profile: ProfilePayload
    var healthSnapshot: HealthSnapshotPayload
    var mealContext: MealContextPayload
    var latestCheckIn: CheckIn?
    var coachMemory: CoachMemoryPromptPayload
}

private struct WorkoutCoachRequest: Encodable {
    var profile: ProfilePayload
    var healthSnapshot: HealthSnapshotPayload
    var latestCheckIn: CheckIn
    var workoutMemory: WorkoutMemoryPayload
    var coachMemory: CoachMemoryPromptPayload
}

private struct DietCoachResponse: Decodable {
    var insights: [DietCoachInsight]
    var model: String
}

private struct WorkoutCoachResponse: Decodable {
    var plan: WorkoutPlan
    var model: String
}

private struct WorkoutMemoryPayload: Encodable {
    var recentCount: Int
    var completedCount: Int
    var partialCount: Int
    var skippedCount: Int
    var highFatigueOrDifficulty: Bool
    var painFlag: String?
    var repeatedSkippedExercises: [String]
    var repeatedFocusAreas: [String]
    var recommendation: String
    var coachNote: String

    init(_ summary: WorkoutMemorySummary) {
        recentCount = summary.recentCount
        completedCount = summary.completedCount
        partialCount = summary.partialCount
        skippedCount = summary.skippedCount
        highFatigueOrDifficulty = summary.highFatigueOrDifficulty
        painFlag = summary.painFlag?.rawValue
        repeatedSkippedExercises = summary.repeatedSkippedExercises
        repeatedFocusAreas = summary.repeatedFocusAreas
        recommendation = summary.recommendation.rawValue
        coachNote = summary.coachNote
    }
}

private struct ProfilePayload: Encodable {
    var displayName: String
    var ageRange: String?
    var sex: String?
    var heightCm: Double?
    var currentWeightKg: Double?
    var targetBodyDirection: String
    var activityLevel: String
    var dietaryPreferences: [String]
    var dietaryRestrictions: [String]
    var typicalMealSchedule: String
    var coachingTone: String
    var workoutLocation: String
    var trainingExperience: String
    var currentFitnessLevel: String
    var preferredWorkoutDurationMinutes: Int
    var weeklyWorkoutTarget: Int
    var availableEquipment: [String]
    var preferredFocusAreas: [String]
    var preferredExercises: [String]
    var dislikedExercises: [String]
    var workoutLimitationsNote: String
    var importantNotes: [String]

    init(profile: UserProfile) {
        displayName = profile.displayName
        ageRange = profile.ageRange?.rawValue
        sex = profile.sex?.rawValue
        heightCm = profile.heightCm
        currentWeightKg = profile.currentWeightKg
        targetBodyDirection = profile.targetBodyDirection.rawValue
        activityLevel = profile.activityLevel.rawValue
        dietaryPreferences = profile.dietaryPreferences
        dietaryRestrictions = profile.dietaryRestrictions
        typicalMealSchedule = profile.typicalMealSchedule
        coachingTone = profile.coachingTone.rawValue
        workoutLocation = profile.workoutLocation.rawValue
        trainingExperience = profile.trainingExperience.rawValue
        currentFitnessLevel = profile.currentFitnessLevel.rawValue
        preferredWorkoutDurationMinutes = profile.preferredWorkoutDurationMinutes
        weeklyWorkoutTarget = profile.weeklyWorkoutTarget
        availableEquipment = profile.availableEquipment
        preferredFocusAreas = profile.preferredFocusAreas
        preferredExercises = profile.preferredExercises
        dislikedExercises = profile.dislikedExercises
        workoutLimitationsNote = profile.workoutLimitationsNote
        importantNotes = profile.importantNotes
    }
}

private struct HealthSnapshotPayload: Encodable {
    var date: String
    var steps: Int
    var activeEnergyKcal: Double
    var exerciseMinutes: Int
    var sleepHours: Double?
    var bodyMassKg: Double?
    var dietaryTotals: DietaryTotals
    var metricAvailability: [String: HealthMetricAvailability]?

    init(snapshot: HealthSnapshot) {
        date = ISO8601DateFormatter().string(from: snapshot.date)
        steps = snapshot.steps
        activeEnergyKcal = snapshot.activeEnergyKcal
        exerciseMinutes = snapshot.exerciseMinutes
        sleepHours = snapshot.sleepHours
        bodyMassKg = snapshot.bodyMassKg
        dietaryTotals = snapshot.dietaryTotals
        metricAvailability = snapshot.metricAvailability
    }
}

private struct MealContextPayload: Encodable {
    var summary: String
    var totals: DietaryTotals
    var mealCount: Int
    var contextKey: String

    init(context: MealAIContext) {
        summary = context.summary
        totals = context.totals
        mealCount = context.mealCount
        contextKey = context.contextKey
    }
}
