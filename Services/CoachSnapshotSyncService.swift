import Foundation
import Supabase

final class CoachSnapshotSyncService: CoachSnapshotSyncing {
    private let client: SupabaseClient
    private let calendar: Calendar

    init(supabaseService: SupabaseService, calendar: Calendar = .current) {
        client = supabaseService.client
        self.calendar = calendar
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func fetchSnapshot(for userId: UUID, on date: Date) async throws -> CoachSnapshot? {
        let snapshotRows: [CoachSnapshotRow] = try await client
            .from("coach_snapshots")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("snapshot_date", value: dateKey(for: date))
            .limit(1)
            .execute()
            .value

        guard let snapshotRow = snapshotRows.first else {
            return nil
        }

        let cardRows: [CoachCardRow] = try await client
            .from("coach_cards")
            .select()
            .eq("snapshot_id", value: snapshotRow.id.uuidString)
            .order("sort_order", ascending: true)
            .execute()
            .value

        return snapshotRow.snapshot(cards: cardRows.map(\.card), calendar: calendar)
    }

    func saveSnapshot(_ snapshot: CoachSnapshot, coachMemory: CoachMemorySummary?) async throws {
        let snapshotDate = dateKey(for: snapshot.snapshotDate)
        let existingSnapshotId = try await fetchSnapshotId(for: snapshot.userId, snapshotDate: snapshotDate)
        let snapshotId = existingSnapshotId ?? snapshot.id
        let snapshotRow = CoachSnapshotRow(
            snapshot: snapshot,
            id: snapshotId,
            snapshotDate: snapshotDate,
            coachMemory: coachMemory
        )
        let cardRows = snapshot.cards.enumerated().map { index, card in
            CoachCardRow(userId: snapshot.userId, snapshotId: snapshotId, card: card, sortOrder: index)
        }

        try await client
            .from("coach_snapshots")
            .upsert(snapshotRow, onConflict: "user_id,snapshot_date")
            .execute()

        try await client
            .from("coach_cards")
            .delete()
            .eq("snapshot_id", value: snapshotId.uuidString)
            .execute()

        guard !cardRows.isEmpty else {
            return
        }

        try await client
            .from("coach_cards")
            .insert(cardRows)
            .execute()
    }

    private func fetchSnapshotId(for userId: UUID, snapshotDate: String) async throws -> UUID? {
        let snapshotRows: [CoachSnapshotIdRow] = try await client
            .from("coach_snapshots")
            .select("id")
            .eq("user_id", value: userId.uuidString)
            .eq("snapshot_date", value: snapshotDate)
            .limit(1)
            .execute()
            .value

        return snapshotRows.first?.id
    }

    private func dateKey(for date: Date) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 1970
        let month = components.month ?? 1
        let day = components.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }
}

private struct CoachSnapshotRow: Codable {
    var id: UUID
    var userId: UUID
    var snapshotDate: String
    var healthSnapshot: HealthSnapshot
    var aiContextState: CoachSnapshotContext
    var model: String
    var createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case snapshotDate = "snapshot_date"
        case healthSnapshot = "health_snapshot"
        case aiContextState = "ai_context_state"
        case model
        case createdAt = "created_at"
    }

    init(snapshot: CoachSnapshot, id: UUID, snapshotDate: String, coachMemory: CoachMemorySummary?) {
        self.id = id
        userId = snapshot.userId
        self.snapshotDate = snapshotDate
        healthSnapshot = snapshot.healthSnapshot
        aiContextState = CoachSnapshotContext(
            source: snapshot.model,
            generatedAt: snapshot.createdAt,
            coachMemory: coachMemory
        )
        model = snapshot.model
        createdAt = snapshot.createdAt
    }

    func snapshot(cards: [CoachCard], calendar: Calendar) -> CoachSnapshot {
        CoachSnapshot(
            id: id,
            userId: userId,
            snapshotDate: Self.date(from: snapshotDate, calendar: calendar),
            healthSnapshot: healthSnapshot,
            cards: cards,
            model: model,
            coachMemoryKey: aiContextState.coachMemoryKey,
            createdAt: createdAt ?? .now
        )
    }

    private static func date(from key: String, calendar: Calendar) -> Date {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else {
            return .now
        }

        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) ?? .now
    }
}

private struct CoachSnapshotIdRow: Decodable {
    var id: UUID
}

private struct CoachSnapshotContext: Codable {
    var source: String
    var generatedAt: Date
    var coachMemoryKey: String?
    var coachMemory: CoachMemoryPromptPayload?

    enum CodingKeys: String, CodingKey {
        case source
        case generatedAt = "generated_at"
        case coachMemoryKey = "coach_memory_key"
        case coachMemory = "coach_memory"
    }

    init(source: String, generatedAt: Date, coachMemory: CoachMemorySummary?) {
        self.source = source
        self.generatedAt = generatedAt
        coachMemoryKey = coachMemory?.memoryKey
        self.coachMemory = coachMemory?.promptPayload
    }
}

private struct CoachCardRow: Codable {
    var id: UUID
    var userId: UUID
    var snapshotId: UUID
    var cardType: String
    var title: String
    var summary: String
    var action: String
    var whyThisToday: String
    var confidence: Double
    var sortOrder: Int

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case snapshotId = "snapshot_id"
        case cardType = "card_type"
        case title
        case summary
        case action
        case whyThisToday = "why_this_today"
        case confidence
        case sortOrder = "sort_order"
    }

    init(userId: UUID, snapshotId: UUID, card: CoachCard, sortOrder: Int) {
        id = card.id
        self.userId = userId
        self.snapshotId = snapshotId
        cardType = card.type.rawValue
        title = card.title
        summary = card.summary
        action = card.action
        whyThisToday = card.whyThisToday
        confidence = card.confidence
        self.sortOrder = sortOrder
    }

    var card: CoachCard {
        CoachCard(
            id: id,
            type: CoachCardType(rawValue: cardType) ?? .lifestyle,
            title: title,
            summary: summary,
            action: action,
            whyThisToday: whyThisToday,
            confidence: confidence
        )
    }
}
