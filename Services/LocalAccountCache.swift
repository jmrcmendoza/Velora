import Foundation

struct CachedAccount: Codable {
    var profile: UserProfile
    var settings: UserSettings?
    var pendingPreferencesSync: Bool?
}

@MainActor
final class LocalAccountCache {
    private let directory: URL

    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VeloraAccounts", isDirectory: true)
    }

    func load(for userID: UUID) -> CachedAccount? {
        guard let data = try? Data(contentsOf: file(for: userID)),
              let cached = try? JSONDecoder().decode(CachedAccount.self, from: data),
              cached.profile.id == userID else { return nil }
        return cached
    }

    func save(profile: UserProfile, settings: UserSettings?, pendingSync: Bool = false) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(CachedAccount(profile: profile, settings: settings, pendingPreferencesSync: pendingSync))
        try data.write(to: file(for: profile.id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func file(for userID: UUID) -> URL {
        directory.appendingPathComponent(userID.uuidString.lowercased()).appendingPathExtension("json")
    }
}
