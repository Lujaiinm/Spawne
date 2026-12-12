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

    func canHostTournaments() async throws -> Bool {
        guard let user = Auth.auth().currentUser else { return false }
        let token = try await user.getIDTokenResult()
        return token.claims["tournamentHost"] as? Bool == true
    }
}
