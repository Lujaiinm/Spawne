import Foundation
import FirebaseAuth

/// Shared Firebase Authentication entry point used by the Spawne features.
@MainActor
final class AuthService {
    static let shared = AuthService()

    private init() {}

    var currentUserId: String? {
        Auth.auth().currentUser?.uid
    }

    /// Reuses an existing signed-in user; otherwise creates an anonymous Firebase user.
    func signInIfNeeded() async throws -> String {
        if let user = Auth.auth().currentUser {
            return user.uid
        }

        let result = try await Auth.auth().signInAnonymously()
        return result.user.uid
    }
}
