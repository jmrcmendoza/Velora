import Foundation

struct AuthenticatedUser: Identifiable, Equatable {
    var id: UUID
    var email: String?
    var requiresEmailConfirmation: Bool
}

