import Foundation

// MARK: - Open Trivia DB models

/// One multiple-choice question from the Open Trivia DB API.
nonisolated struct TriviaQuestion: Equatable, Sendable {
    let prompt: String
    let correctAnswer: String
    let wrongAnswers: [String]
}

nonisolated enum TriviaDifficulty: String, Sendable {
    case easy
    case medium
}

nonisolated enum TriviaAPIError: LocalizedError {
    case badResponse
    case noMoreQuestions
    case busy

    var errorDescription: String? {
        switch self {
        case .badResponse:
            return "Open Trivia DB sent an unexpected reply. Please try again."
        case .noMoreQuestions:
            return "Open Trivia DB has no more new questions for this category."
        case .busy:
            return "Open Trivia DB is busy. Wait a few seconds and try again."
        }
    }
}

// MARK: - Open Trivia DB service

/// Calls the Open Trivia DB API (https://opentdb.com, free, no key, CC BY-SA 4.0).
///
/// Only the admin's Question Bank screen uses this service. The API sends the correct
/// answers together with the questions, so players never call it directly: they would be
/// able to read the answers. The admin's app publishes the questions and the answer keys
/// to separate Firestore documents instead.
final class TriviaAPIService {
    static let shared = TriviaAPIService()

    private let baseURL = "https://opentdb.com"
    /// Category 15 is "Entertainment: Video Games" (more than 1,000 questions).
    private let categoryID = 15
    /// The API allows one question request every 5 seconds for each network.
    private let requestGap = 5.2
    private let maximumAttempts = 4
    private var lastRequest: Date?

    private init() {}

    /// A session token makes the API leave out questions it has already sent.
    func requestToken() async throws -> String {
        let reply: TokenReply = try await get("/api_token.php", [URLQueryItem(name: "command", value: "request")])
        guard reply.response_code == 0, let token = reply.token else { throw TriviaAPIError.badResponse }
        return token
    }

    /// Fetches up to 50 questions. Waits for the API's rate limit and retries short network failures.
    func fetchQuestions(amount: Int, difficulty: TriviaDifficulty, token: String) async throws -> [TriviaQuestion] {
        let query = [
            URLQueryItem(name: "amount", value: String(min(max(amount, 1), 50))),
            URLQueryItem(name: "category", value: String(categoryID)),
            URLQueryItem(name: "difficulty", value: difficulty.rawValue),
            URLQueryItem(name: "type", value: "multiple"),
            URLQueryItem(name: "encode", value: "url3986"),
            URLQueryItem(name: "token", value: token)
        ]

        var lastError: Error = TriviaAPIError.busy
        for _ in 0..<maximumAttempts {
            try await waitForRateLimit()
            do {
                let reply: QuestionReply = try await get("/api.php", query)
                switch reply.response_code {
                case 0:
                    return reply.results.map(\.parsed)
                case 1, 4:
                    throw TriviaAPIError.noMoreQuestions
                case 5:
                    lastError = TriviaAPIError.busy
                default:
                    throw TriviaAPIError.badResponse
                }
            } catch let error as URLError where error.code != .cancelled {
                lastError = error
            } catch TriviaAPIError.busy {
                lastError = TriviaAPIError.busy
            }
        }
        throw lastError
    }

    private func waitForRateLimit() async throws {
        if let lastRequest {
            let wait = requestGap - Date().timeIntervalSince(lastRequest)
            if wait > 0 { try await Task.sleep(for: .seconds(wait)) }
        }
        lastRequest = Date()
    }

    private func get<Reply: Decodable>(_ path: String, _ query: [URLQueryItem]) async throws -> Reply {
        guard var components = URLComponents(string: baseURL + path) else { throw TriviaAPIError.badResponse }
        components.queryItems = query
        guard let url = components.url else { throw TriviaAPIError.badResponse }

        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 15))
        guard let http = response as? HTTPURLResponse else { throw TriviaAPIError.badResponse }
        if http.statusCode == 429 { throw TriviaAPIError.busy }
        guard (200...299).contains(http.statusCode) else { throw TriviaAPIError.badResponse }
        do {
            return try JSONDecoder().decode(Reply.self, from: data)
        } catch {
            throw TriviaAPIError.badResponse
        }
    }
}

private nonisolated struct TokenReply: Decodable {
    let response_code: Int
    let token: String?
}

private nonisolated struct QuestionReply: Decodable {
    let response_code: Int
    let results: [Item]

    nonisolated struct Item: Decodable {
        let question: String
        let correct_answer: String
        let incorrect_answers: [String]

        /// The API percent-encodes its text (`encode=url3986`) so quotes and accents arrive intact.
        var parsed: TriviaQuestion {
            TriviaQuestion(
                prompt: Self.decode(question),
                correctAnswer: Self.decode(correct_answer),
                wrongAnswers: incorrect_answers.map { Self.decode($0) }
            )
        }

        private static func decode(_ text: String) -> String {
            (text.removingPercentEncoding ?? text).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}
