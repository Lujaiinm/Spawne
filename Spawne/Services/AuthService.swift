import FirebaseAuth

@MainActor
final class AuthService {
    static let shared = AuthService()

    private var signInTask: Task<String, Error>?

    private init() {}

    var currentUserId: String? {
        Auth.auth().currentUser?.uid
    }

    func signInIfNeeded() async throws -> String {
        if let currentUserId {
            return currentUserId
        }
        if let signInTask {
            return try await signInTask.value
        }

        let task = Task {
            let result = try await Auth.auth().signInAnonymously()
            return result.user.uid
        }
        signInTask = task
        defer { signInTask = nil }
        return try await task.value
    }

    func tournamentAccess(refresh: Bool = false) async throws -> (canHost: Bool, isAdmin: Bool) {
        guard let user = Auth.auth().currentUser else { return (false, false) }
        let token = try await user.getIDTokenResult(forcingRefresh: refresh)
        guard currentUserId == user.uid else { return (false, false) }
        return (token.claims["tournamentHost"] as? Bool == true, token.claims["admin"] as? Bool == true)
    }
}
