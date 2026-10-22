import CryptoKit
import Foundation

struct MealEstimateResult: Codable, Equatable {
    var mealName: String
    var servingsText: String
    var caloriesKcal: Double
    var proteinG: Double
    var carbsG: Double
    var fatG: Double
    var fiberG: Double
    var sugarG: Double
    var saturatedFatG: Double
    var sodiumMg: Double
    var confidence: Double
    var assumptions: [String]

    enum CodingKeys: String, CodingKey {
        case mealName
        case servingsText
        case caloriesKcal
        case proteinG
        case carbsG
        case fatG
        case fiberG
        case sugarG
        case saturatedFatG
        case sodiumMg
        case confidence
        case assumptions
    }

    init(
        mealName: String,
        servingsText: String,
        caloriesKcal: Double,
        proteinG: Double,
        carbsG: Double,
        fatG: Double,
        fiberG: Double = 0,
        sugarG: Double = 0,
        saturatedFatG: Double = 0,
        sodiumMg: Double = 0,
        confidence: Double,
        assumptions: [String]
    ) {
        self.mealName = mealName
        self.servingsText = servingsText
        self.caloriesKcal = caloriesKcal
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
        self.fiberG = fiberG
        self.sugarG = sugarG
        self.saturatedFatG = saturatedFatG
        self.sodiumMg = sodiumMg
        self.confidence = confidence
        self.assumptions = assumptions
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mealName = try container.decode(String.self, forKey: .mealName)
        servingsText = try container.decode(String.self, forKey: .servingsText)
        caloriesKcal = try container.decode(Double.self, forKey: .caloriesKcal)
        proteinG = try container.decode(Double.self, forKey: .proteinG)
        carbsG = try container.decode(Double.self, forKey: .carbsG)
        fatG = try container.decode(Double.self, forKey: .fatG)
        fiberG = try container.decodeIfPresent(Double.self, forKey: .fiberG) ?? 0
        sugarG = try container.decodeIfPresent(Double.self, forKey: .sugarG) ?? 0
        saturatedFatG = try container.decodeIfPresent(Double.self, forKey: .saturatedFatG) ?? 0
        sodiumMg = try container.decodeIfPresent(Double.self, forKey: .sodiumMg) ?? 0
        confidence = try container.decode(Double.self, forKey: .confidence)
        assumptions = try container.decode([String].self, forKey: .assumptions)
    }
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
    var healthSyncVersion: Int? = nil

    var displayPhotoPath: String? {
        guard let localPhotoPath, FileManager.default.fileExists(atPath: localPhotoPath) else {
            return nil
        }

        return localPhotoPath
    }
}

struct MealDetailTemplate: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var normalizedTitle: String
    var details: String
    var useCount: Int
    var lastUsedAt: Date
    var sourceMealRecordId: UUID?

    var previewText: String {
        details
            .split(whereSeparator: \.isNewline)
            .first
            .map(String.init) ?? details
    }

    static func normalizedTitle(for title: String) -> String {
        title
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    static func title(for mealName: String, details: String) -> String {
        let trimmedMealName = mealName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedMealName.isEmpty && Self.normalizedTitle(for: trimmedMealName) != "meal" {
            return trimmedMealName
        }

        let detailTitle = details
            .split(whereSeparator: \.isNewline)
            .first
            .map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if detailTitle.count > 72 {
            return String(detailTitle.prefix(72)).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return detailTitle.isEmpty ? "Meal" : detailTitle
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
                fatG: totals.fatG + values.fatG,
                fiberG: totals.fiberG + values.fiberG,
                sugarG: totals.sugarG + values.sugarG,
                saturatedFatG: totals.saturatedFatG + values.saturatedFatG,
                sodiumMg: totals.sodiumMg + values.sodiumMg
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
            return "No meals saved for today yet. Meal totals are 0 kcal, 0g protein, 0g carbs, 0g fat, 0g fiber, 0g sugar, 0g saturated fat, and 0mg sodium."
        }

        let mealWord = meals.count == 1 ? "meal" : "meals"
        let latestNames = meals
            .prefix(3)
            .map { $0.finalUserEditedValues.mealName.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "; ")

        var parts = [
            "Today: \(meals.count) saved \(mealWord), \(format(totals.caloriesKcal)) kcal, \(format(totals.proteinG))g protein, \(format(totals.carbsG))g carbs, \(format(totals.fatG))g fat, \(format(totals.fiberG))g fiber, \(format(totals.sugarG))g sugar, \(format(totals.saturatedFatG))g saturated fat, \(format(totals.sodiumMg))mg sodium."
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
                keyFormat(values.fiberG),
                keyFormat(values.sugarG),
                keyFormat(values.saturatedFatG),
                keyFormat(values.sodiumMg),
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
