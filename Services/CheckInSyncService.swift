import Foundation
import Supabase

final class CheckInSyncService: CheckInSyncing {
    private let client: SupabaseClient

    init(supabaseService: SupabaseService) {
        client = supabaseService.client
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func fetchLatestCheckIn(for userId: UUID) async throws -> CheckIn? {
        let rows: [CheckInRow] = try await client
            .from("check_ins")
            .select()
            .eq("user_id", value: userId.uuidString)
            .order("checked_in_at", ascending: false)
            .limit(1)
            .execute()
            .value

        return rows.first?.checkIn
    }

    func saveCheckIn(_ checkIn: CheckIn) async throws {
        let row = CheckInRow(checkIn: checkIn)

        try await client
            .from("check_ins")
            .upsert(row, onConflict: "id")
            .execute()
    }
}

private struct CheckInRow: Codable {
    var id: UUID
    var userId: UUID
    var checkedInAt: Date
    var energyLevel: Int
    var hungerLevel: Int
    var stressLevel: Int
    var sorenessLevel: Int
    var availableMinutes: Int
    var notes: String

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case checkedInAt = "checked_in_at"
        case energyLevel = "energy_level"
        case hungerLevel = "hunger_level"
        case stressLevel = "stress_level"
        case sorenessLevel = "soreness_level"
        case availableMinutes = "available_minutes"
        case notes
    }

    init(checkIn: CheckIn) {
        id = checkIn.id
        userId = checkIn.userId
        checkedInAt = checkIn.checkedInAt
        energyLevel = checkIn.energyLevel
        hungerLevel = checkIn.hungerLevel
        stressLevel = checkIn.stressLevel
        sorenessLevel = checkIn.sorenessLevel
        availableMinutes = checkIn.availableMinutes
        notes = checkIn.notes
    }

    var checkIn: CheckIn {
        CheckIn(
            id: id,
            userId: userId,
            checkedInAt: checkedInAt,
            energyLevel: energyLevel,
            hungerLevel: hungerLevel,
            stressLevel: stressLevel,
            sorenessLevel: sorenessLevel,
            availableMinutes: availableMinutes,
            notes: notes
        )
    }
}
