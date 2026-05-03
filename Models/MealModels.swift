import Foundation

struct MealEstimateResult: Codable, Equatable {
    var mealName: String
    var servingsText: String
    var caloriesKcal: Double
    var proteinG: Double
    var carbsG: Double
    var fatG: Double
    var confidence: Double
    var assumptions: [String]
}

struct MealRecord: Identifiable, Codable, Equatable {
    var id: UUID
    var capturedAt: Date
    var photoPath: String?
    var rawEstimate: MealEstimateResult
    var finalUserEditedValues: MealEstimateResult
    var healthKitWriteStatus: HealthKitWriteStatus
}

enum HealthKitWriteStatus: String, Codable {
    case notRequested
    case pendingReview
    case saved
    case failed
}

