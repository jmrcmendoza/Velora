import Foundation
import Supabase

enum AuthServiceError: LocalizedError {
    case familyInviteRequired
    case invalidRecoveryLink

    var errorDescription: String? {
        switch self {
        case .familyInviteRequired:
            "This email is not on the Velora family invite list."
        case .invalidRecoveryLink:
            "This recovery link is invalid or expired. Request a new email and open its link on this device."
        }
    }
}

final class AuthService: AuthServicing {
    private let client: SupabaseClient

    var currentUser: AuthenticatedUser? {
        client.auth.currentUser.map {
            AuthenticatedUser(
                id: $0.id,
                email: $0.email,
                requiresEmailConfirmation: false
            )
        }
    }

    init(supabaseService: SupabaseService) {
        client = supabaseService.client
    }

    convenience init() throws {
        try self.init(supabaseService: SupabaseService())
    }

    func restoreSessionUser() async -> AuthenticatedUser? {
        do {
            let session = try await client.auth.session
            guard try await isCurrentUserFamilyAllowed() else {
                try? await client.auth.signOut()
                return nil
            }

            return AuthenticatedUser(
                id: session.user.id,
                email: session.user.email,
                requiresEmailConfirmation: false
            )
        } catch {
            return nil
        }
    }

    func signIn(email: String, password: String) async throws -> AuthenticatedUser {
        let session = try await client.auth.signIn(
            email: normalizedEmail(email),
            password: password
        )
        try await ensureCurrentUserFamilyAllowed()

        return AuthenticatedUser(
            id: session.user.id,
            email: session.user.email,
            requiresEmailConfirmation: false
        )
    }

    func register(email: String, password: String) async throws -> AuthenticatedUser {
        let response = try await client.auth.signUp(
            email: normalizedEmail(email),
            password: password
        )
        if response.session != nil {
            try await ensureCurrentUserFamilyAllowed()
        }

        return AuthenticatedUser(
            id: response.user.id,
            email: response.user.email,
            requiresEmailConfirmation: response.session == nil
        )
    }

    func updatePassword(_ newPassword: String) async throws {
        try await client.auth.update(user: UserAttributes(password: newPassword))
    }

    static let recoveryRedirectURL = URL(string: "app.velora.ios://auth/recovery?type=recovery")!

    func requestPasswordRecovery(email: String) async throws {
        try await client.auth.resetPasswordForEmail(
            normalizedEmail(email),
            redirectTo: Self.recoveryRedirectURL
        )
    }

    func handleRecoveryCallback(_ url: URL) async throws -> AuthenticatedUser {
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let fragment = URLComponents(string: "https://recovery.invalid/?" + (url.fragment ?? ""))?.queryItems ?? []
        guard url.scheme == Self.recoveryRedirectURL.scheme,
              url.host == "auth", url.path == "/recovery",
              (query + fragment).contains(where: { $0.name == "type" && $0.value == "recovery" }) else {
            throw AuthServiceError.invalidRecoveryLink
        }
        // Supabase validates the single-use code/tokens before a recovery session is accepted.
        let session = try await client.auth.session(from: url)
        try await ensureCurrentUserFamilyAllowed()
        return AuthenticatedUser(id: session.user.id, email: session.user.email, requiresEmailConfirmation: false)
    }

    func signOut() async throws {
        try await client.auth.signOut()
    }

    private func normalizedEmail(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func ensureCurrentUserFamilyAllowed() async throws {
        guard try await isCurrentUserFamilyAllowed() else {
            try? await client.auth.signOut()
            throw AuthServiceError.familyInviteRequired
        }
    }

    private func isCurrentUserFamilyAllowed() async throws -> Bool {
        try await client
            .rpc("is_current_user_family_allowed")
            .execute()
            .value
    }
}
