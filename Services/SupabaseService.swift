import Foundation
import Supabase

enum SupabaseConfigurationError: LocalizedError {
    case missingURL
    case missingPublishableKey

    var errorDescription: String? {
        switch self {
        case .missingURL:
            "Missing SUPABASE_URL in Config/Local.xcconfig."
        case .missingPublishableKey:
            "Missing SUPABASE_PUBLISHABLE_KEY in Config/Local.xcconfig."
        }
    }
}

final class SupabaseService {
    let client: SupabaseClient

    init(config: AppConfig.Type = AppConfig.self) throws {
        guard let url = config.supabaseURL else {
            throw SupabaseConfigurationError.missingURL
        }

        guard let key = config.supabasePublishableKey else {
            throw SupabaseConfigurationError.missingPublishableKey
        }

        client = SupabaseClient(
            supabaseURL: url,
            supabaseKey: key
        )
    }
}

