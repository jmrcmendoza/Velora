import Foundation
import Supabase

enum AuthServiceError: LocalizedError {
    case familyInviteRequired

    var errorDescription: String? {
        switch self {
        case .familyInviteRequired:
            "This email is not on the Velora family invite list."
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
