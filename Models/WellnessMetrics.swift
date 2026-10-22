import Foundation

enum HealthMetric: String, CaseIterable, Codable, Sendable {
    case steps, activeEnergy, exercise, sleep, bodyMass, workouts
    case calories, protein, carbs, fat, fiber, sugar, saturatedFat, sodium
}

/// Empty Health queries cannot distinguish missing records from denied read access.
enum HealthMetricAvailability: Codable, Equatable, Sendable {
    case available
    case noData
    case failed(String)

    var isAvailable: Bool {
        if case .available = self { return true }
        return false
    }

    var message: String? {
        switch self {
        case .available: nil
        case .noData: "No synced data"
        case .failed(let message): message
        }
    }

    private enum CodingKeys: String, CodingKey { case status, message }
    private enum Status: String, Codable { case available, noData, failed }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Status.self, forKey: .status) {
        case .available: self = .available
        case .noData: self = .noData
        case .failed: self = .failed(try container.decodeIfPresent(String.self, forKey: .message) ?? "Health data could not be refreshed.")
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .available: try container.encode(Status.available, forKey: .status)
        case .noData: try container.encode(Status.noData, forKey: .status)
        case .failed(let message):
            try container.encode(Status.failed, forKey: .status)
            try container.encode(message, forKey: .message)
        }
    }
}

enum SleepIntervalUnion {
    /// Count an instant once even when several devices record the same sleep.
    static func totalSeconds(_ intervals: [DateInterval], clippedTo window: DateInterval) -> TimeInterval {
        let clipped = intervals.compactMap { interval -> DateInterval? in
            let start = max(interval.start, window.start)
            let end = min(interval.end, window.end)
            return end > start ? DateInterval(start: start, end: end) : nil
        }.sorted { $0.start < $1.start }

        guard var current = clipped.first else { return 0 }
        var total: TimeInterval = 0
        for interval in clipped.dropFirst() {
            if interval.start <= current.end {
                current = DateInterval(start: current.start, end: max(current.end, interval.end))
            } else {
                total += current.duration
                current = interval
            }
        }
        return total + current.duration
    }
}

struct HealthMealWriteResult: Equatable {
    var sampleIDs: [String]
    var writtenFields: [String]
    var missingFields: [String]

    var didWrite: Bool { !sampleIDs.isEmpty && !writtenFields.isEmpty }
    var message: String {
        if !didWrite {
            return missingFields.isEmpty
                ? "Meal saved in Velora. There are no nutrition values to write to Apple Health."
                : "Meal saved in Velora. Apple Health access is missing for \(missingFields.joined(separator: ", "))."
        }
        return missingFields.isEmpty
            ? "Meal nutrition saved to Apple Health."
            : "Allowed nutrition fields saved to Apple Health. Missing access: \(missingFields.joined(separator: ", "))."
    }
}

enum MealHealthIdentity {
    static func syncIdentifier(mealID: UUID, nutrientIdentifier: String) -> String {
        "velora.meal.\(mealID.uuidString.lowercased()).\(nutrientIdentifier)"
    }
}
