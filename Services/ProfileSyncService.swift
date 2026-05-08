import Foundation
import Supabase

final class ProfileSyncService: ProfileSyncing {
    private let client: SupabaseClient

    init(supabaseService: SupabaseService) {
        client = supabaseService.client
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func upsertProfile(_ profile: UserProfile) async throws {
        let row = ProfileRow(profile: profile)

        try await client
            .from("profiles")
            .upsert(row, onConflict: "id")
            .execute()
    }

    func fetchProfile(for userId: UUID) async throws -> UserProfile? {
        let rows: [ProfileRow] = try await client
            .from("profiles")
            .select()
            .eq("id", value: userId.uuidString)
            .limit(1)
            .execute()
            .value

        return rows.first?.profile
    }
}

final class UserSettingsSyncService: UserSettingsSyncing {
    private let client: SupabaseClient

    init(supabaseService: SupabaseService) {
        client = supabaseService.client
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func fetchSettings(for userId: UUID) async throws -> UserSettings? {
        let rows: [UserSettingsRow] = try await client
            .from("user_settings")
            .select()
            .eq("user_id", value: userId.uuidString)
            .limit(1)
            .execute()
            .value

        return rows.first?.settings
    }

    func saveSettings(_ settings: UserSettings) async throws {
        try await client
            .from("user_settings")
            .upsert(UserSettingsRow(settings: settings), onConflict: "user_id")
            .execute()
    }
}

private struct ProfileRow: Codable {
    var id: UUID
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
    var workoutLocation: String?
    var trainingExperience: String?
    var currentFitnessLevel: String?
    var preferredWorkoutDurationMinutes: Int?
    var weeklyWorkoutTarget: Int?
    var availableEquipment: [String]?
    var preferredFocusAreas: [String]?
    var preferredExercises: [String]?
    var dislikedExercises: [String]?
    var workoutLimitationsNote: String?
    var onboardingCompletedAt: Date?
    var updatedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case ageRange = "age_range"
        case sex
        case heightCm = "height_cm"
        case currentWeightKg = "current_weight_kg"
        case targetBodyDirection = "target_body_direction"
        case activityLevel = "activity_level"
        case dietaryPreferences = "dietary_preferences"
        case dietaryRestrictions = "dietary_restrictions"
        case typicalMealSchedule = "typical_meal_schedule"
        case coachingTone = "coaching_tone"
        case workoutLocation = "workout_location"
        case trainingExperience = "training_experience"
        case currentFitnessLevel = "current_fitness_level"
        case preferredWorkoutDurationMinutes = "preferred_workout_duration_minutes"
        case weeklyWorkoutTarget = "weekly_workout_target"
        case availableEquipment = "available_equipment"
        case preferredFocusAreas = "preferred_focus_areas"
        case preferredExercises = "preferred_exercises"
        case dislikedExercises = "disliked_exercises"
        case workoutLimitationsNote = "workout_limitations_note"
        case onboardingCompletedAt = "onboarding_completed_at"
        case updatedAt = "updated_at"
    }

    init(profile: UserProfile) {
        id = profile.id
        displayName = profile.displayName
        ageRange = profile.ageRange?.databaseValue
        sex = profile.sex?.databaseValue
        heightCm = profile.heightCm
        currentWeightKg = profile.currentWeightKg
        targetBodyDirection = profile.targetBodyDirection.databaseValue
        activityLevel = profile.activityLevel.databaseValue
        dietaryPreferences = profile.dietaryPreferences
        dietaryRestrictions = profile.dietaryRestrictions
        typicalMealSchedule = profile.typicalMealSchedule
        coachingTone = profile.coachingTone.databaseValue
        workoutLocation = profile.workoutLocation.databaseValue
        trainingExperience = profile.trainingExperience.databaseValue
        currentFitnessLevel = profile.currentFitnessLevel.databaseValue
        preferredWorkoutDurationMinutes = profile.preferredWorkoutDurationMinutes
        weeklyWorkoutTarget = profile.weeklyWorkoutTarget
        availableEquipment = profile.availableEquipment
        preferredFocusAreas = profile.preferredFocusAreas
        preferredExercises = profile.preferredExercises
        dislikedExercises = profile.dislikedExercises
        workoutLimitationsNote = profile.workoutLimitationsNote
        onboardingCompletedAt = .now
        updatedAt = nil
    }

    var profile: UserProfile {
        UserProfile(
            id: id,
            displayName: displayName,
            ageRange: ageRange.flatMap(AgeRange.init(databaseValue:)),
            sex: sex.flatMap(BiologicalSex.init(databaseValue:)),
            heightCm: heightCm,
            currentWeightKg: currentWeightKg,
            targetBodyDirection: TargetBodyDirection(databaseValue: targetBodyDirection) ?? .maintain,
            activityLevel: ActivityLevel(databaseValue: activityLevel) ?? .moderate,
            dietaryPreferences: dietaryPreferences,
            dietaryRestrictions: dietaryRestrictions,
            typicalMealSchedule: typicalMealSchedule,
            coachingTone: CoachingTone(databaseValue: coachingTone) ?? .calm,
            workoutLocation: workoutLocation.flatMap(WorkoutLocation.init(databaseValue:)) ?? .home,
            trainingExperience: trainingExperience.flatMap(TrainingExperience.init(databaseValue:)) ?? .beginner,
            currentFitnessLevel: currentFitnessLevel.flatMap(CurrentFitnessLevel.init(databaseValue:)) ?? .starting,
            preferredWorkoutDurationMinutes: UserProfile.clampedWorkoutDuration(preferredWorkoutDurationMinutes ?? 30),
            weeklyWorkoutTarget: UserProfile.clampedWeeklyWorkoutTarget(weeklyWorkoutTarget ?? 3),
            availableEquipment: availableEquipment ?? [],
            preferredFocusAreas: preferredFocusAreas ?? [],
            preferredExercises: preferredExercises ?? [],
            dislikedExercises: dislikedExercises ?? [],
            workoutLimitationsNote: workoutLimitationsNote ?? "",
            importantNotes: [],
            updatedAt: updatedAt ?? onboardingCompletedAt ?? .now
        )
    }
}

private struct UserSettingsRow: Codable {
    var userId: UUID
    var selectedModel: String
    var unitSystem: String
    var writebackConfirmationRequired: Bool
    var syncEnabled: Bool
    var lastCoachGenerationDate: Date?
    var updatedAt: Date?

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case selectedModel = "selected_model"
        case unitSystem = "unit_system"
        case writebackConfirmationRequired = "writeback_confirmation_required"
        case syncEnabled = "sync_enabled"
        case lastCoachGenerationDate = "last_coach_generation_date"
        case updatedAt = "updated_at"
    }

    init(settings: UserSettings) {
        userId = settings.userId
        selectedModel = settings.selectedModel
        unitSystem = settings.unitSystem.rawValue
        writebackConfirmationRequired = settings.writebackConfirmationRequired
        syncEnabled = settings.syncEnabled
        lastCoachGenerationDate = settings.lastCoachGenerationDate
        updatedAt = nil
    }

    var settings: UserSettings {
        UserSettings(
            userId: userId,
            selectedModel: selectedModel,
            goal: .maintain,
            unitSystem: UnitSystem(rawValue: unitSystem) ?? .metric,
            writebackConfirmationRequired: writebackConfirmationRequired,
            syncEnabled: syncEnabled,
            lastCoachGenerationDate: lastCoachGenerationDate,
            updatedAt: updatedAt
        )
    }
}

private extension AgeRange {
    init?(databaseValue: String) {
        switch databaseValue {
        case "under_18":
            self = .under18
        case "18_24":
            self = .eighteenTo24
        case "25_34":
            self = .twentyFiveTo34
        case "35_44":
            self = .thirtyFiveTo44
        case "45_54":
            self = .fortyFiveTo54
        case "55_plus":
            self = .fiftyFivePlus
        default:
            return nil
        }
    }
}

private extension BiologicalSex {
    init?(databaseValue: String) {
        switch databaseValue {
        case "female":
            self = .female
        case "male":
            self = .male
        case "prefer_not_to_say":
            self = .preferNotToSay
        default:
            return nil
        }
    }
}

private extension TargetBodyDirection {
    init?(databaseValue: String) {
        switch databaseValue {
        case "leaner":
            self = .leaner
        case "build_muscle":
            self = .buildMuscle
        case "maintain_current_body":
            self = .maintain
        case "fitness_performance":
            self = .performance
        default:
            return nil
        }
    }
}

private extension ActivityLevel {
    init?(databaseValue: String) {
        switch databaseValue {
        case "light":
            self = .light
        case "moderate":
            self = .moderate
        case "active":
            self = .active
        case "very_active":
            self = .veryActive
        default:
            return nil
        }
    }
}

private extension CoachingTone {
    init?(databaseValue: String) {
        switch databaseValue {
        case "calm":
            self = .calm
        case "direct":
            self = .direct
        case "encouraging":
            self = .encouraging
        default:
            return nil
        }
    }
}

private extension WorkoutLocation {
    init?(databaseValue: String) {
        switch databaseValue {
        case "home":
            self = .home
        case "gym":
            self = .gym
        case "outdoors":
            self = .outdoors
        case "mixed":
            self = .mixed
        default:
            return nil
        }
    }
}

private extension TrainingExperience {
    init?(databaseValue: String) {
        switch databaseValue {
        case "beginner":
            self = .beginner
        case "returning":
            self = .returning
        case "intermediate":
            self = .intermediate
        case "advanced":
            self = .advanced
        default:
            return nil
        }
    }
}

private extension CurrentFitnessLevel {
    init?(databaseValue: String) {
        switch databaseValue {
        case "starting":
            self = .starting
        case "building_base":
            self = .buildingBase
        case "consistent":
            self = .consistent
        case "performance_focused":
            self = .performanceFocused
        default:
            return nil
        }
    }
}

private extension AgeRange {
    var databaseValue: String {
        switch self {
        case .under18:
            "under_18"
        case .eighteenTo24:
            "18_24"
        case .twentyFiveTo34:
            "25_34"
        case .thirtyFiveTo44:
            "35_44"
        case .fortyFiveTo54:
            "45_54"
        case .fiftyFivePlus:
            "55_plus"
        }
    }
}

private extension BiologicalSex {
    var databaseValue: String {
        switch self {
        case .female:
            "female"
        case .male:
            "male"
        case .preferNotToSay:
            "prefer_not_to_say"
        }
    }
}

private extension TargetBodyDirection {
    var databaseValue: String {
        switch self {
        case .leaner:
            "leaner"
        case .buildMuscle:
            "build_muscle"
        case .maintain:
            "maintain_current_body"
        case .performance:
            "fitness_performance"
        }
    }
}

private extension ActivityLevel {
    var databaseValue: String {
        switch self {
        case .light:
            "light"
        case .moderate:
            "moderate"
        case .active:
            "active"
        case .veryActive:
            "very_active"
        }
    }
}

private extension CoachingTone {
    var databaseValue: String {
        switch self {
        case .calm:
            "calm"
        case .direct:
            "direct"
        case .encouraging:
            "encouraging"
        }
    }
}

private extension WorkoutLocation {
    var databaseValue: String {
        switch self {
        case .home:
            "home"
        case .gym:
            "gym"
        case .outdoors:
            "outdoors"
        case .mixed:
            "mixed"
        }
    }
}

private extension TrainingExperience {
    var databaseValue: String {
        switch self {
        case .beginner:
            "beginner"
        case .returning:
            "returning"
        case .intermediate:
            "intermediate"
        case .advanced:
            "advanced"
        }
    }
}

private extension CurrentFitnessLevel {
    var databaseValue: String {
        switch self {
        case .starting:
            "starting"
        case .buildingBase:
            "building_base"
        case .consistent:
            "consistent"
        case .performanceFocused:
            "performance_focused"
        }
    }
}
