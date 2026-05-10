import CryptoKit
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
    var localPhotoPath: String?
    var photoStoragePath: String?
    var rawEstimate: MealEstimateResult
    var finalUserEditedValues: MealEstimateResult
    var healthKitWriteStatus: HealthKitWriteStatus
    var healthKitSampleIds: [String]

    var displayPhotoPath: String? {
        guard let localPhotoPath, FileManager.default.fileExists(atPath: localPhotoPath) else {
            return nil
        }

        return localPhotoPath
    }
}

enum HealthKitWriteStatus: String, Codable {
    case notRequested
    case pendingReview
    case saved
    case failed
}

extension Collection where Element == MealRecord {
    var dietaryTotals: DietaryTotals {
        reduce(DietaryTotals.zero) { totals, meal in
            let values = meal.finalUserEditedValues

            return DietaryTotals(
                caloriesKcal: totals.caloriesKcal + values.caloriesKcal,
                proteinG: totals.proteinG + values.proteinG,
                carbsG: totals.carbsG + values.carbsG,
                fatG: totals.fatG + values.fatG
            )
        }
    }
}

struct MealAIContext: Codable, Equatable {
    var summary: String
    var totals: DietaryTotals
    var mealCount: Int
    var contextKey: String

    init(meals: [MealRecord]) {
        let sortedMeals = meals.sorted { $0.capturedAt > $1.capturedAt }
        totals = sortedMeals.dietaryTotals
        mealCount = sortedMeals.count
        contextKey = Self.makeContextKey(from: sortedMeals)
        summary = Self.makeSummary(from: sortedMeals, totals: totals)
    }

    private static func makeSummary(from meals: [MealRecord], totals: DietaryTotals) -> String {
        guard !meals.isEmpty else {
            return "No meals saved for today yet. Meal totals are 0 kcal, 0g protein, 0g carbs, and 0g fat."
        }

        let mealWord = meals.count == 1 ? "meal" : "meals"
        let latestNames = meals
            .prefix(3)
            .map { $0.finalUserEditedValues.mealName.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "; ")

        var parts = [
            "Today: \(meals.count) saved \(mealWord), \(format(totals.caloriesKcal)) kcal, \(format(totals.proteinG))g protein, \(format(totals.carbsG))g carbs, \(format(totals.fatG))g fat."
        ]

        if !latestNames.isEmpty {
            parts.append("Latest meals: \(latestNames).")
        }

        let lowConfidenceMeals = meals.filter { $0.finalUserEditedValues.confidence > 0 && $0.finalUserEditedValues.confidence < 0.55 }
        if !lowConfidenceMeals.isEmpty {
            parts.append("\(lowConfidenceMeals.count) meal estimate had lower confidence; use reviewed values as the source of truth.")
        }

        return parts.joined(separator: " ")
    }

    private static func makeContextKey(from meals: [MealRecord]) -> String {
        let source = meals.map { meal in
            let values = meal.finalUserEditedValues
            return [
                meal.id.uuidString,
                ISO8601DateFormatter().string(from: meal.capturedAt),
                values.mealName,
                values.servingsText,
                keyFormat(values.caloriesKcal),
                keyFormat(values.proteinG),
                keyFormat(values.carbsG),
                keyFormat(values.fatG),
                keyFormat(values.confidence),
                values.assumptions.joined(separator: "|")
            ].joined(separator: "\u{1F}")
        }
        .joined(separator: "\u{1E}")

        let digest = SHA256.hash(data: Data(source.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func format(_ value: Double) -> String {
        value.formatted(.number.grouping(.never).precision(.fractionLength(0...1)))
    }

    private static func keyFormat(_ value: Double) -> String {
        String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}
