import Foundation

enum AppConfig {
    static var supabaseURL: URL? {
        guard let value = stringValue(for: "SUPABASE_URL") else {
            return nil
        }

        return URL(string: value)
    }

    static var supabasePublishableKey: String? {
        stringValue(for: "SUPABASE_PUBLISHABLE_KEY")
    }

    static var isSupabaseConfigured: Bool {
        supabaseURL != nil && supabasePublishableKey != nil
    }

    private static func stringValue(for key: String) -> String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
            return nil
        }

        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

