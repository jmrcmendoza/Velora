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
    var importantNotes: [String]
    var updatedAt: Date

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
        importantNotes: [],
        updatedAt: .now
    )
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
