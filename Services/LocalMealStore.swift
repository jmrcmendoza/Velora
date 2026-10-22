import Foundation

struct StoredMeal: Codable, Equatable, Identifiable {
    var meal: MealRecord
    var revision: Int = Int(Date().timeIntervalSince1970 * 1_000)
    var needsCloudSync = true
    var needsPhotoUpload = false
    var needsPhotoDeletion: Bool?
    var healthWriteRequested: Bool?
    var needsHealthSync = false
    var isDeleted = false
    var healthMessage: String?
    var lastSyncError: String?
    var updatedAt: Date = .now

    var id: UUID { meal.id }
    var hasPendingWork: Bool {
        needsCloudSync || needsPhotoUpload || needsHealthSync || needsPhotoDeletion == true
            || (isDeleted && meal.localPhotoPath != nil)
    }
}

@MainActor
protocol LocalMealStoring {
    func load(for userID: UUID) throws -> [StoredMeal]
    func save(_ meals: [StoredMeal], for userID: UUID) throws
}

@MainActor
final class LocalMealStore: LocalMealStoring {
    private let directory: URL

    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VeloraMeals", isDirectory: true)
    }

    func load(for userID: UUID) throws -> [StoredMeal] {
        let file = fileURL(for: userID)
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        // A corrupt store is surfaced, never silently replaced with an empty one.
        return try JSONDecoder().decode([StoredMeal].self, from: Data(contentsOf: file))
    }

    func save(_ meals: [StoredMeal], for userID: UUID) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(meals.sorted { $0.meal.capturedAt > $1.meal.capturedAt })
        try data.write(to: fileURL(for: userID), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func fileURL(for userID: UUID) -> URL {
        directory.appendingPathComponent(userID.uuidString.lowercased()).appendingPathExtension("json")
    }
}

enum MealOperationError: LocalizedError {
    case signInRequired, operationInProgress, mealNotFound

    var errorDescription: String? {
        switch self {
        case .signInRequired: "Sign in before saving a meal."
        case .operationInProgress: "This meal is still being saved. Please try again shortly."
        case .mealNotFound: "This meal is no longer available. Refresh your journal and try again."
        }
    }
}

enum MealValidationError: LocalizedError {
    case invalidNutrition
    var errorDescription: String? { "Enter valid, nonnegative nutrition numbers before saving." }
}
