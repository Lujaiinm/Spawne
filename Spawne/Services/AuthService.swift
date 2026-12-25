import FirebaseAuth
import Foundation

@MainActor
final class AuthService {
    static let shared = AuthService()

    private init() {}

    private(set) var registrationGamertag: String?

    var currentUserId: String? {
        Auth.auth().currentUser?.uid
    }

    var currentEmail: String? { Auth.auth().currentUser?.email }
    var isGuest: Bool { Auth.auth().currentUser?.isAnonymous == true }

    func signInIfNeeded() async throws -> String {
        guard let currentUserId else { throw AccountError.signInRequired }
        return currentUserId
    }

    func continueAsGuest() async throws {
        _ = try await Auth.auth().signInAnonymously()
    }

    func signIn(email: String, password: String) async throws {
        _ = try await Auth.auth().signIn(withEmail: email, password: password)
    }

    func createAccount(email: String, password: String, gamertag: String? = nil) async throws {
        registrationGamertag = gamertag
        do {
            _ = try await Auth.auth().createUser(withEmail: email, password: password)
        } catch {
            registrationGamertag = nil
            throw error
        }
    }

    func takeRegistrationGamertag() -> String? {
        defer { registrationGamertag = nil }
        return registrationGamertag
    }

    func addGuestLogin(email: String, password: String) async throws {
        guard let user = Auth.auth().currentUser, user.isAnonymous else {
            throw AccountError.guestRequired
        }
        let credential = EmailAuthProvider.credential(withEmail: email, password: password)
        _ = try await user.link(with: credential)
    }

    func resetPassword(email: String) async throws {
        do {
            try await Auth.auth().sendPasswordReset(withEmail: email)
        } catch where AuthErrorCode(rawValue: (error as NSError).code) == .userNotFound {
            // Use the same result for existing and unknown addresses.
        }
    }

    func requestEmailChange(to newEmail: String, password: String) async throws {
        guard let user = Auth.auth().currentUser, let email = user.email else { throw AccountError.signInRequired }
        let credential = EmailAuthProvider.credential(withEmail: email, password: password)
        _ = try await user.reauthenticate(with: credential)
        guard currentUserId == user.uid else { throw AccountError.signInRequired }
        try await user.sendEmailVerification(beforeUpdatingEmail: newEmail)
    }

    func signOut() throws {
        try Auth.auth().signOut()
    }

    func tournamentAccess(refresh: Bool = false) async throws -> (canHost: Bool, isAdmin: Bool) {
        guard let user = Auth.auth().currentUser else { return (false, false) }
        let token = try await user.getIDTokenResult(forcingRefresh: refresh)
        guard currentUserId == user.uid else { return (false, false) }
        return (token.claims["tournamentHost"] as? Bool == true, token.claims["admin"] as? Bool == true)
    }
}

private enum AccountError: LocalizedError {
    case signInRequired, guestRequired

    var errorDescription: String? {
        switch self {
        case .signInRequired: "Sign in to Spawne to continue."
        case .guestRequired: "Open this option from your guest account."
        }
    }
}
