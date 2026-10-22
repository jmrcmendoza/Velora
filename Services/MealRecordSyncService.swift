import Foundation
import Supabase

final class MealRecordSyncService: MealRecordSyncing {
    private let client: SupabaseClient
    private let calendar: Calendar
    private let dateFormatter: ISO8601DateFormatter

    init(supabaseService: SupabaseService, calendar: Calendar = .current) {
        client = supabaseService.client
        self.calendar = calendar

        dateFormatter = ISO8601DateFormatter()
        dateFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func fetchMeals(for userId: UUID, on date: Date) async throws -> [MealRecord] {
        let startOfDay = calendar.startOfDay(for: date)
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay) ?? date

        return try await fetchMeals(for: userId, from: startOfDay, to: endOfDay)
    }

    func fetchMeals(for userId: UUID, from start: Date, to end: Date) async throws -> [MealRecord] {

        let rows: [MealRecordRow] = try await client
            .from("meal_records")
            .select()
            .eq("user_id", value: userId.uuidString)
            .gte("captured_at", value: dateFormatter.string(from: start))
            .lt("captured_at", value: dateFormatter.string(from: end))
            .order("captured_at", ascending: false)
            .execute()
            .value

        return rows.map(\.mealRecord)
    }

    func deleteMeal(id: UUID, for userId: UUID) async throws {
        try await client.from("meal_records").delete()
            .eq("id", value: id.uuidString)
            .eq("user_id", value: userId.uuidString)
            .execute()
    }

    func saveMeal(_ meal: MealRecord, for userId: UUID) async throws {
        let row = MealRecordRow(meal: meal, userId: userId)

        do {
            try await client
                .from("meal_records")
                .upsert(row, onConflict: "id")
                .execute()
        } catch let error as PostgrestError where error.isMissingExpandedNutritionColumn {
            let legacyRow = LegacyMealRecordRow(meal: meal, userId: userId)

            try await client
                .from("meal_records")
                .upsert(legacyRow, onConflict: "id")
                .execute()
        }
    }
}

final class MealDetailTemplateSyncService: MealDetailTemplateSyncing {
    private let client: SupabaseClient

    init(supabaseService: SupabaseService) {
        client = supabaseService.client
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func fetchTemplates(for userId: UUID, limit: Int) async throws -> [MealDetailTemplate] {
        let rows: [MealDetailTemplateRow] = try await client
            .from("meal_detail_templates")
            .select()
            .eq("user_id", value: userId.uuidString)
            .order("last_used_at", ascending: false)
            .order("use_count", ascending: false)
            .limit(limit)
            .execute()
            .value

        return rows.map(\.template)
    }

    func upsertTemplate(title: String, details: String, sourceMealRecordId: UUID?, for userId: UUID) async throws -> MealDetailTemplate {
        let trimmedDetails = details.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedTitle = MealDetailTemplate.normalizedTitle(for: trimmedTitle)
        let now = Date()

        let existingRows: [MealDetailTemplateRow] = try await client
            .from("meal_detail_templates")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("normalized_title", value: normalizedTitle)
            .limit(1)
            .execute()
            .value

        let existing = existingRows.first
        let row = MealDetailTemplateRow(
            id: existing?.id ?? UUID(),
            userId: userId,
            title: trimmedTitle,
            normalizedTitle: normalizedTitle,
            details: trimmedDetails,
            useCount: (existing?.useCount ?? 0) + 1,
            lastUsedAt: now,
            sourceMealRecordId: sourceMealRecordId,
            createdAt: existing?.createdAt ?? now
        )

        try await client
            .from("meal_detail_templates")
            .upsert(row, onConflict: "user_id,normalized_title")
            .execute()

        return row.template
    }
}

final class MealPhotoStorageService: MealPhotoStoring {
    private let client: SupabaseClient
    private let bucketName: String

    init(supabaseService: SupabaseService, bucketName: String = "meal-photos") {
        client = supabaseService.client
        self.bucketName = bucketName
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func uploadMealPhoto(_ imageData: Data, mealId: UUID, userId: UUID, capturedAt: Date) async throws -> String {
        let path = "\(userId.uuidString)/\(mealId.uuidString).jpg"

        try await client.storage
            .from(bucketName)
            .upload(path, data: imageData, options: FileOptions(contentType: "image/jpeg", upsert: true))

        return path
    }

    func downloadMealPhoto(storagePath: String) async throws -> Data {
        try await client.storage
            .from(bucketName)
            .download(path: storagePath)
    }

    func deleteMealPhoto(storagePath: String) async throws {
        try await client.storage.from(bucketName).remove(paths: [storagePath])
    }
}

private struct MealDetailTemplateRow: Codable {
    var id: UUID
    var userId: UUID
    var title: String
    var normalizedTitle: String
    var details: String
    var useCount: Int
    var lastUsedAt: Date
    var sourceMealRecordId: UUID?
    var createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case title
        case normalizedTitle = "normalized_title"
        case details
        case useCount = "use_count"
        case lastUsedAt = "last_used_at"
        case sourceMealRecordId = "source_meal_record_id"
        case createdAt = "created_at"
    }

    var template: MealDetailTemplate {
        MealDetailTemplate(
            id: id,
            title: title,
            normalizedTitle: normalizedTitle,
            details: details,
            useCount: useCount,
            lastUsedAt: lastUsedAt,
            sourceMealRecordId: sourceMealRecordId
        )
    }
}

private struct MealRecordRow: Codable {
    var id: UUID
    var userId: UUID
    var capturedAt: Date
    var photoStoragePath: String?
    var mealName: String
    var servingsText: String
    var rawEstimate: MealEstimateResult
    var finalUserEditedValues: MealEstimateResult
    var caloriesKcal: Double
    var proteinG: Double
    var carbsG: Double
    var fatG: Double
    var fiberG: Double?
    var sugarG: Double?
    var saturatedFatG: Double?
    var sodiumMg: Double?
    var confidence: Double
    var assumptions: [String]
    var healthkitWriteStatus: String
    var healthkitSampleIds: [String]
    var healthSyncVersion: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case capturedAt = "captured_at"
        case photoStoragePath = "photo_storage_path"
        case mealName = "meal_name"
        case servingsText = "servings_text"
        case rawEstimate = "raw_estimate"
        case finalUserEditedValues = "final_user_edited_values"
        case caloriesKcal = "calories_kcal"
        case proteinG = "protein_g"
        case carbsG = "carbs_g"
        case fatG = "fat_g"
        case fiberG = "fiber_g"
        case sugarG = "sugar_g"
        case saturatedFatG = "saturated_fat_g"
        case sodiumMg = "sodium_mg"
        case confidence
        case assumptions
        case healthkitWriteStatus = "healthkit_write_status"
        case healthkitSampleIds = "healthkit_sample_ids"
        case healthSyncVersion = "health_sync_version"
    }

    init(meal: MealRecord, userId: UUID) {
        let finalValues = meal.finalUserEditedValues

        id = meal.id
        self.userId = userId
        capturedAt = meal.capturedAt
        photoStoragePath = meal.photoStoragePath
        mealName = finalValues.mealName
        servingsText = finalValues.servingsText
        rawEstimate = meal.rawEstimate
        finalUserEditedValues = finalValues
        caloriesKcal = finalValues.caloriesKcal
        proteinG = finalValues.proteinG
        carbsG = finalValues.carbsG
        fatG = finalValues.fatG
        fiberG = finalValues.fiberG
        sugarG = finalValues.sugarG
        saturatedFatG = finalValues.saturatedFatG
        sodiumMg = finalValues.sodiumMg
        confidence = finalValues.confidence
        assumptions = finalValues.assumptions
        healthkitWriteStatus = meal.healthKitWriteStatus.databaseValue
        healthkitSampleIds = meal.healthKitSampleIds
        healthSyncVersion = meal.healthSyncVersion
    }

    var mealRecord: MealRecord {
        MealRecord(
            id: id,
            capturedAt: capturedAt,
            localPhotoPath: nil,
            photoStoragePath: photoStoragePath,
            rawEstimate: rawEstimate,
            finalUserEditedValues: finalUserEditedValues,
            healthKitWriteStatus: HealthKitWriteStatus(databaseValue: healthkitWriteStatus) ?? .notRequested,
            healthKitSampleIds: healthkitSampleIds,
            healthSyncVersion: healthSyncVersion
        )
    }
}

private struct LegacyMealRecordRow: Encodable {
    var id: UUID
    var userId: UUID
    var capturedAt: Date
    var photoStoragePath: String?
    var mealName: String
    var servingsText: String
    var rawEstimate: MealEstimateResult
    var finalUserEditedValues: MealEstimateResult
    var caloriesKcal: Double
    var proteinG: Double
    var carbsG: Double
    var fatG: Double
    var confidence: Double
    var assumptions: [String]
    var healthkitWriteStatus: String
    var healthkitSampleIds: [String]

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case capturedAt = "captured_at"
        case photoStoragePath = "photo_storage_path"
        case mealName = "meal_name"
        case servingsText = "servings_text"
        case rawEstimate = "raw_estimate"
        case finalUserEditedValues = "final_user_edited_values"
        case caloriesKcal = "calories_kcal"
        case proteinG = "protein_g"
        case carbsG = "carbs_g"
        case fatG = "fat_g"
        case confidence
        case assumptions
        case healthkitWriteStatus = "healthkit_write_status"
        case healthkitSampleIds = "healthkit_sample_ids"
    }

    init(meal: MealRecord, userId: UUID) {
        let finalValues = meal.finalUserEditedValues

        id = meal.id
        self.userId = userId
        capturedAt = meal.capturedAt
        photoStoragePath = meal.photoStoragePath
        mealName = finalValues.mealName
        servingsText = finalValues.servingsText
        rawEstimate = meal.rawEstimate
        finalUserEditedValues = finalValues
        caloriesKcal = finalValues.caloriesKcal
        proteinG = finalValues.proteinG
        carbsG = finalValues.carbsG
        fatG = finalValues.fatG
        confidence = finalValues.confidence
        assumptions = finalValues.assumptions
        healthkitWriteStatus = meal.healthKitWriteStatus.databaseValue
        healthkitSampleIds = meal.healthKitSampleIds
    }
}

private extension PostgrestError {
    var isMissingExpandedNutritionColumn: Bool {
        let searchableText = [
            message,
            detail,
            hint,
            code,
        ]
        .compactMap { $0?.lowercased() }
        .joined(separator: " ")

        return searchableText.contains("schema cache")
            && (
                searchableText.contains("fiber_g")
                    || searchableText.contains("sugar_g")
                    || searchableText.contains("saturated_fat_g")
                    || searchableText.contains("sodium_mg")
            )
    }
}

private extension HealthKitWriteStatus {
    init?(databaseValue: String) {
        switch databaseValue {
        case "not_requested":
            self = .notRequested
        case "pending_review":
            self = .pendingReview
        case "saved":
            self = .saved
        case "failed":
            self = .failed
        default:
            return nil
        }
    }

    var databaseValue: String {
        switch self {
        case .notRequested:
            "not_requested"
        case .pendingReview:
            "pending_review"
        case .saved:
            "saved"
        case .failed:
            "failed"
        }
    }
}
