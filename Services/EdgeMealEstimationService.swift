import Foundation
import Supabase

final class EdgeMealEstimationService: MealEstimating {
    private let client: SupabaseClient

    init(supabaseService: SupabaseService) {
        client = supabaseService.client
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func estimateMeal(from imageData: Data, details: String, profile: UserProfile) async throws -> MealEstimateResult {
        let request = MealEstimateRequest(
            imageBase64: imageData.base64EncodedString(),
            mimeType: "image/jpeg",
            mealDetails: details,
            profile: ProfilePayload(profile: profile)
        )

        return try await client.functions.invoke(
            "meal-estimate",
            options: FunctionInvokeOptions(body: request)
        )
    }
}

private struct MealEstimateRequest: Encodable {
    var imageBase64: String
    var mimeType: String
    var mealDetails: String
    var profile: ProfilePayload
}

private struct ProfilePayload: Encodable {
    var ageRange: String?
    var sex: String?
    var heightCm: Double?
    var currentWeightKg: Double?
    var targetBodyDirection: String
    var activityLevel: String
    var dietaryPreferences: [String]
    var dietaryRestrictions: [String]
    var typicalMealSchedule: String

    init(profile: UserProfile) {
        ageRange = profile.ageRange?.rawValue
        sex = profile.sex?.rawValue
        heightCm = profile.heightCm
        currentWeightKg = profile.currentWeightKg
        targetBodyDirection = profile.targetBodyDirection.rawValue
        activityLevel = profile.activityLevel.rawValue
        dietaryPreferences = profile.dietaryPreferences
        dietaryRestrictions = profile.dietaryRestrictions
        typicalMealSchedule = profile.typicalMealSchedule
    }
}
