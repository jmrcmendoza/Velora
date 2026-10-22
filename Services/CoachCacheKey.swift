import Foundation
import CryptoKit

/// Bump when prompts or local coaching behavior changes. Never stores raw health inputs in a key.
enum CoachCacheKey {
    static let promptVersion = "2026-10-22-v2"

    static func make(kind: String, profile: UserProfile, components: [String]) -> String {
        digest([promptVersion, kind, profileFingerprint(profile)] + components)
    }

    static func profileFingerprint(_ profile: UserProfile) -> String {
        var canonical = profile
        canonical.updatedAt = Date(timeIntervalSince1970: 0)
        canonical.dietaryPreferences.sort()
        canonical.dietaryRestrictions.sort()
        canonical.availableEquipment.sort()
        canonical.preferredFocusAreas.sort()
        canonical.preferredExercises.sort()
        canonical.dislikedExercises.sort()
        canonical.importantNotes.sort()
        return digest(canonical)
    }

    static func healthFingerprint(_ snapshot: HealthSnapshot) -> String {
        var canonical = snapshot
        // Fetch time is not a health reading; day scoping happens in the result query.
        canonical.date = Date(timeIntervalSince1970: 0)
        return digest(canonical)
    }

    static func digest<Value: Encodable>(_ value: Value) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(value) else { return UUID().uuidString }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
