import FirebaseAuth
import FirebaseCore
import Foundation

@MainActor
enum UsernameService {
    static func normalized(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let name = trimmed.hasPrefix("@") ? String(trimmed.dropFirst()) : trimmed
        return name.range(of: "^[a-z0-9_]{3,24}$", options: .regularExpression) != nil ? name : nil
    }

    static func signIn(username: String, password: String) async throws {
        guard let name = normalized(username) else { throw UsernameError.invalid }
        let result = try await call("spawneResolveLogin", data: ["username": name, "password": password])
        guard let email = result["email"], !email.isEmpty else { throw UsernameError.unavailable }
        try await AuthService.shared.signIn(email: email, password: password)
    }

    static func currentUsername() async throws -> String {
        try await registeredCall([:])["username"] ?? ""
    }

    static func save(_ username: String) async throws -> String {
        guard let name = normalized(username) else { throw UsernameError.invalid }
        return try await registeredCall(["username": name])["username"] ?? name
    }

    private static func registeredCall(_ data: [String: String]) async throws -> [String: String] {
        guard let user = Auth.auth().currentUser else { throw UsernameError.signIn }
        let token = try await user.getIDToken()
        return try await call("spawneAccountUsername", data: data, token: token)
    }

    private static func call(_ name: String, data: [String: String], token: String? = nil) async throws -> [String: String] {
        guard let project = FirebaseApp.app()?.options.projectID,
              let url = URL(string: "https://us-central1-\(project).cloudfunctions.net/\(name)") else {
            throw UsernameError.unavailable
        }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        request.httpBody = try JSONEncoder().encode(["data": data])
        let (bytes, _) = try await URLSession.shared.data(for: request)
        if let payload = try? JSONDecoder().decode(CallableResponse.self, from: bytes) {
            if let result = payload.result { return result }
            switch payload.error?.status {
            case "ALREADY_EXISTS": throw UsernameError.taken
            case "INVALID_ARGUMENT": throw UsernameError.invalid
            case "UNAUTHENTICATED" where token == nil: throw UsernameError.credentials
            case "FAILED_PRECONDITION", "UNAUTHENTICATED": throw UsernameError.signIn
            default: break
            }
        }
        throw UsernameError.unavailable
    }

    private struct CallableResponse: Decodable {
        let result: [String: String]?
        let error: Failure?
        struct Failure: Decodable { let status: String }
    }
}

private enum UsernameError: LocalizedError {
    case invalid, unavailable, taken, signIn, credentials
    var errorDescription: String? {
        switch self {
        case .invalid: "Use 3–24 letters, numbers, or underscores for your username."
        case .unavailable: "Username login is unavailable right now. You can still sign in with email."
        case .taken: "That username is taken. Choose another one."
        case .signIn: "Sign in with your email and password first."
        case .credentials: "That username and password didn’t match. Check both or sign in with email."
        }
    }
}
