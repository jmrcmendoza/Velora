import Foundation
import Supabase

final class ImportantNotesSyncService: ImportantNotesSyncing {
    private let client: SupabaseClient

    init(supabaseService: SupabaseService) {
        client = supabaseService.client
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func replaceActiveNotes(_ notes: [String], for userId: UUID) async throws {
        try await deactivateExistingNotes(for: userId)

        let rows = notes
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { ImportantNoteRow(userId: userId, body: $0) }

        guard !rows.isEmpty else {
            return
        }

        try await client
            .from("important_notes")
            .insert(rows)
            .execute()
    }

    private func deactivateExistingNotes(for userId: UUID) async throws {
        let update = ImportantNoteUpdate(isActive: false)

        try await client
            .from("important_notes")
            .update(update)
            .eq("user_id", value: userId.uuidString)
            .eq("is_active", value: true)
            .execute()
    }
}

private struct ImportantNoteRow: Encodable {
    var userId: UUID
    var body: String

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case body
    }
}

private struct ImportantNoteUpdate: Encodable {
    var isActive: Bool

    enum CodingKeys: String, CodingKey {
        case isActive = "is_active"
    }
}

