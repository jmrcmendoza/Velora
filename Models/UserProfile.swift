import Foundation

struct UserProfile: Identifiable, Codable, Equatable {
    var id: UUID
    var displayName: String
    var ageRange: AgeRange?
    var sex: BiologicalSex?
    var heightCm: Double?
    var currentWeightKg: Double?
    var targetBodyDirection: TargetBodyDirection
    var activityLevel: ActivityLevel
    var dietaryPreferences: [String]
    var dietaryRestrictions: [String]
    var typicalMealSchedule: String
    var coachingTone: CoachingTone
    var workoutLocation: WorkoutLocation
    var trainingExperience: TrainingExperience
    var currentFitnessLevel: CurrentFitnessLevel
    var preferredWorkoutDurationMinutes: Int
    var weeklyWorkoutTarget: Int
    var availableEquipment: [String]
    var preferredFocusAreas: [String]
    var preferredExercises: [String]
    var dislikedExercises: [String]
    var workoutLimitationsNote: String
    var importantNotes: [String]
    var updatedAt: Date

    init(
        id: UUID,
        displayName: String,
        ageRange: AgeRange?,
        sex: BiologicalSex?,
        heightCm: Double?,
        currentWeightKg: Double?,
        targetBodyDirection: TargetBodyDirection,
        activityLevel: ActivityLevel,
        dietaryPreferences: [String],
        dietaryRestrictions: [String],
        typicalMealSchedule: String,
        coachingTone: CoachingTone,
        workoutLocation: WorkoutLocation = .home,
        trainingExperience: TrainingExperience = .beginner,
        currentFitnessLevel: CurrentFitnessLevel = .starting,
        preferredWorkoutDurationMinutes: Int = 30,
        weeklyWorkoutTarget: Int = 3,
        availableEquipment: [String] = [],
        preferredFocusAreas: [String] = [],
        preferredExercises: [String] = [],
        dislikedExercises: [String] = [],
        workoutLimitationsNote: String = "",
        importantNotes: [String],
        updatedAt: Date
    ) {
        self.id = id
        self.displayName = displayName
        self.ageRange = ageRange
        self.sex = sex
        self.heightCm = heightCm
        self.currentWeightKg = currentWeightKg
        self.targetBodyDirection = targetBodyDirection
        self.activityLevel = activityLevel
        self.dietaryPreferences = dietaryPreferences
        self.dietaryRestrictions = dietaryRestrictions
        self.typicalMealSchedule = typicalMealSchedule
        self.coachingTone = coachingTone
        self.workoutLocation = workoutLocation
        self.trainingExperience = trainingExperience
        self.currentFitnessLevel = currentFitnessLevel
        self.preferredWorkoutDurationMinutes = Self.clampedWorkoutDuration(preferredWorkoutDurationMinutes)
        self.weeklyWorkoutTarget = Self.clampedWeeklyWorkoutTarget(weeklyWorkoutTarget)
        self.availableEquipment = availableEquipment
        self.preferredFocusAreas = preferredFocusAreas
        self.preferredExercises = preferredExercises
        self.dislikedExercises = dislikedExercises
        self.workoutLimitationsNote = workoutLimitationsNote
        self.importantNotes = importantNotes
        self.updatedAt = updatedAt
    }

    static let empty = UserProfile(
        id: UUID(),
        displayName: "",
        ageRange: nil,
        sex: nil,
        heightCm: nil,
        currentWeightKg: nil,
        targetBodyDirection: .maintain,
        activityLevel: .moderate,
        dietaryPreferences: [],
        dietaryRestrictions: [],
        typicalMealSchedule: "",
        coachingTone: .calm,
        workoutLocation: .home,
        trainingExperience: .beginner,
        currentFitnessLevel: .starting,
        preferredWorkoutDurationMinutes: 30,
        weeklyWorkoutTarget: 3,
        availableEquipment: [],
        preferredFocusAreas: [],
        preferredExercises: [],
        dislikedExercises: [],
        workoutLimitationsNote: "",
        importantNotes: [],
        updatedAt: .now
    )

    static func clampedWorkoutDuration(_ value: Int) -> Int {
        min(max(value, 5), 120)
    }

    static func clampedWeeklyWorkoutTarget(_ value: Int) -> Int {
        min(max(value, 1), 7)
    }

    var firstName: String? {
        displayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace)
            .first
            .map(String.init)
    }
}

enum AgeRange: String, CaseIterable, Codable, Identifiable {
    case under18 = "Under 18"
    case eighteenTo24 = "18-24"
    case twentyFiveTo34 = "25-34"
    case thirtyFiveTo44 = "35-44"
    case fortyFiveTo54 = "45-54"
    case fiftyFivePlus = "55+"

    var id: String { rawValue }
}

enum BiologicalSex: String, CaseIterable, Codable, Identifiable {
    case female = "Female"
    case male = "Male"
    case preferNotToSay = "Prefer not to say"

    var id: String { rawValue }
}

enum TargetBodyDirection: String, CaseIterable, Codable, Identifiable {
    case leaner = "Leaner"
    case buildMuscle = "Build muscle"
    case maintain = "Maintain current body"
    case performance = "Fitness performance"

    var id: String { rawValue }
}

enum ActivityLevel: String, CaseIterable, Codable, Identifiable {
    case light = "Light"
    case moderate = "Moderate"
    case active = "Active"
    case veryActive = "Very active"

    var id: String { rawValue }
}

enum CoachingTone: String, CaseIterable, Codable, Identifiable {
    case calm = "Calm"
    case direct = "Direct"
    case encouraging = "Encouraging"

    var id: String { rawValue }
}

enum WorkoutLocation: String, CaseIterable, Codable, Identifiable {
    case home = "Home"
    case gym = "Gym"
    case outdoors = "Outdoors"
    case mixed = "Mixed"

    var id: String { rawValue }
}

enum TrainingExperience: String, CaseIterable, Codable, Identifiable {
    case beginner = "Beginner"
    case returning = "Returning"
    case intermediate = "Intermediate"
    case advanced = "Advanced"

    var id: String { rawValue }
}

enum CurrentFitnessLevel: String, CaseIterable, Codable, Identifiable {
    case starting = "Starting"
    case buildingBase = "Building base"
    case consistent = "Consistent"
    case performanceFocused = "Performance-focused"

    var id: String { rawValue }
}

enum WorkoutEquipment: String, CaseIterable, Codable, Identifiable, Hashable {
    case none = "None"
    case dumbbells = "Dumbbells"
    case resistanceBands = "Resistance bands"
    case kettlebell = "Kettlebell"
    case bench = "Bench"
    case pullUpBar = "Pull-up bar"
    case cableMachine = "Cable machine"
    case cardioMachine = "Cardio machine"
    case gymAccess = "Gym access"
    case yogaMat = "Yoga mat"

    var id: String { rawValue }
}

enum WorkoutFocusArea: String, CaseIterable, Codable, Identifiable, Hashable {
    case fullBody = "Full body"
    case upperBody = "Upper body"
    case lowerBody = "Lower body"
    case chestAndCore = "Chest and core"
    case core = "Core"
    case mobility = "Mobility"
    case cardio = "Cardio"
    case strength = "Strength"

    var id: String { rawValue }
}

struct UserSettings: Codable, Equatable {
    var userId: UUID
    var selectedModel: String
    var goal: TargetBodyDirection
    var unitSystem: UnitSystem
    var writebackConfirmationRequired: Bool
    var syncEnabled: Bool
    var lastCoachGenerationDate: Date?
    var updatedAt: Date?

    static func defaults(for userId: UUID, goal: TargetBodyDirection = .maintain) -> UserSettings {
        UserSettings(
            userId: userId,
            selectedModel: "gpt-4o",
            goal: goal,
            unitSystem: .metric,
            writebackConfirmationRequired: false,
            syncEnabled: true,
            lastCoachGenerationDate: nil,
            updatedAt: nil
        )
    }
}

enum UnitSystem: String, CaseIterable, Codable, Identifiable {
    case metric
    case imperial

    var id: String { rawValue }

    var title: String {
        switch self {
        case .metric:
            "Metric"
        case .imperial:
            "Imperial"
        }
    }
}
