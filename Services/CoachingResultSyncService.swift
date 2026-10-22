import Foundation
import Supabase

final class CoachingResultSyncService: CoachingResultSyncing {
    private let client: SupabaseClient
    private let calendar: Calendar

    init(supabaseService: SupabaseService, calendar: Calendar = .current) {
        client = supabaseService.client
        self.calendar = calendar
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func fetchDietResult(for userId: UUID, on date: Date) async throws -> DietCoachResult? {
        let rows: [DietCoachResultRow] = try await client
            .from("diet_coach_results")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("result_date", value: dateKey(for: date))
            .limit(1)
            .execute()
            .value

        return rows.first?.dietCoachResult(calendar: calendar)
    }

    func saveDietResult(_ result: DietCoachResult) async throws {
        let row = DietCoachResultRow(result: result, resultDate: dateKey(for: result.resultDate))

        try await client
            .from("diet_coach_results")
            .upsert(row, onConflict: "user_id,result_date")
            .execute()
    }

    func fetchWorkoutResult(for userId: UUID, on date: Date) async throws -> WorkoutCoachResult? {
        let rows: [WorkoutCoachResultRow] = try await client
            .from("workout_coach_results")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("result_date", value: dateKey(for: date))
            .order("created_at", ascending: false)
            .limit(1)
            .execute()
            .value

        return rows.first?.workoutCoachResult(calendar: calendar)
    }

    func saveWorkoutResult(_ result: WorkoutCoachResult) async throws {
        let row = WorkoutCoachResultRow(result: result, resultDate: dateKey(for: result.resultDate))

        try await client
            .from("workout_coach_results")
            .upsert(row, onConflict: "id")
            .execute()
    }

    private func dateKey(for date: Date) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 1970
        let month = components.month ?? 1
        let day = components.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }
}

private struct DietCoachResultRow: Codable {
    var id: UUID
    var userId: UUID
    var resultDate: String
    var result: DietCoachResultPayload
    var model: String
    var contextKey: String?
    var createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case resultDate = "result_date"
        case result
        case model
        case contextKey = "context_key"
        case createdAt = "created_at"
    }

    init(result: DietCoachResult, resultDate: String) {
        id = result.id
        userId = result.userId
        self.resultDate = resultDate
        self.result = DietCoachResultPayload(insights: result.insights)
        model = result.model
        contextKey = result.contextKey
        createdAt = result.createdAt
    }

    func dietCoachResult(calendar: Calendar) -> DietCoachResult {
        DietCoachResult(
            id: id,
            userId: userId,
            resultDate: Self.date(from: resultDate, calendar: calendar),
            insights: result.insights,
            model: model,
            contextKey: contextKey,
            createdAt: createdAt ?? .now
        )
    }
}

private struct WorkoutCoachResultRow: Codable {
    var id: UUID
    var userId: UUID
    var resultDate: String
    var checkInId: UUID?
    var result: WorkoutCoachResultPayload
    var model: String
    var contextKey: String?
    var createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case resultDate = "result_date"
        case checkInId = "check_in_id"
        case result
        case model
        case contextKey = "context_key"
        case createdAt = "created_at"
    }

    init(result: WorkoutCoachResult, resultDate: String) {
        id = result.id
        userId = result.userId
        self.resultDate = resultDate
        checkInId = result.checkInId
        self.result = WorkoutCoachResultPayload(plan: result.plan)
        model = result.model
        contextKey = result.contextKey
        createdAt = result.createdAt
    }

    func workoutCoachResult(calendar: Calendar) -> WorkoutCoachResult {
        WorkoutCoachResult(
            id: id,
            userId: userId,
            resultDate: Self.date(from: resultDate, calendar: calendar),
            checkInId: checkInId,
            plan: result.plan,
            model: model,
            contextKey: contextKey,
            createdAt: createdAt ?? .now
        )
    }
}

private struct DietCoachResultPayload: Codable {
    var insights: [DietCoachInsight]
}

private struct WorkoutCoachResultPayload: Codable {
    var plan: WorkoutPlan
}

private extension DietCoachResultRow {
    static func date(from key: String, calendar: Calendar) -> Date {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return .now }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) ?? .now
    }
}

private extension WorkoutCoachResultRow {
    static func date(from key: String, calendar: Calendar) -> Date {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return .now }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) ?? .now
    }
}
