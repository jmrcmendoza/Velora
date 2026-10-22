import Foundation

enum NutritionNumber {
    static func parse(_ input: String, locale: Locale = .current) -> Double? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        let separator = formatter.decimalSeparator ?? "."
        let parts = text.components(separatedBy: separator)
        guard !text.isEmpty, parts.count <= 2,
              parts.contains(where: { !$0.isEmpty }),
              parts.allSatisfy({ $0.allSatisfy { $0.wholeNumberValue != nil } }),
              let value = formatter.number(from: text)?.doubleValue,
              value.isFinite, (0...1_000_000).contains(value) else { return nil }
        return value
    }

    static func format(_ value: Double, locale: Locale = .current) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: value)) ?? "0"
    }
}

extension MealEstimateResult {
    var hasValidNutrition: Bool {
        [caloriesKcal, proteinG, carbsG, fatG, fiberG, sugarG, saturatedFatG, sodiumMg]
            .allSatisfy { $0.isFinite && (0...1_000_000).contains($0) }
    }

    func scaled(by factor: Double) -> MealEstimateResult {
        guard factor.isFinite, factor > 0 else { return self }
        var result = self
        result.caloriesKcal *= factor
        result.proteinG *= factor
        result.carbsG *= factor
        result.fatG *= factor
        result.fiberG *= factor
        result.sugarG *= factor
        result.saturatedFatG *= factor
        result.sodiumMg *= factor
        return result
    }
}

extension UnitSystem {
    func weightText(kilograms: Double) -> String {
        let value = self == .imperial ? kilograms * 2.2046226218 : kilograms
        return "\(NutritionNumber.format(value)) \(self == .imperial ? "lb" : "kg")"
    }

    func heightText(centimeters: Double) -> String {
        if self == .metric { return "\(NutritionNumber.format(centimeters)) cm" }
        let totalInches = Int((centimeters / 2.54).rounded())
        return "\(totalInches / 12) ft \(totalInches % 12) in"
    }
}
