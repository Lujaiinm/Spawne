import Combine
import FirebaseFirestore
import Foundation

/// One day of imported questions, split so the answers never sit next to the questions.
nonisolated struct PreparedDrop: Equatable, Sendable {
    let day: Int
    let questions: [DailyDropQuestion]
    let answers: [String]
    /// Two wrong letters for each question, used by the Hint power-up.
    let hints: [[String]]
}

nonisolated enum QuestionBankBuilder {
    static let easyPerDrop = 2
    static let mediumPerDrop = 1

    /// Leaves out anything the rules or the layout would reject.
    static func isUsable(_ question: TriviaQuestion) -> Bool {
        let options = [question.correctAnswer] + question.wrongAnswers
        return !question.prompt.isEmpty && question.prompt.count <= 200
            && options.count == GamificationRules.answerLetters.count
            && Set(options).count == options.count
            && options.allSatisfy { !$0.isEmpty && $0.count <= 80 }
    }

    /// Two easy questions and one medium question for each day, with shuffled options.
    static func build(days: [Int], easy: [TriviaQuestion], medium: [TriviaQuestion]) -> [PreparedDrop] {
        var drops: [PreparedDrop] = []
        for (index, day) in days.enumerated() {
            let easyStart = index * easyPerDrop
            let mediumStart = index * mediumPerDrop
            guard easy.count >= easyStart + easyPerDrop, medium.count >= mediumStart + mediumPerDrop else { break }
            let picked = Array(easy[easyStart..<(easyStart + easyPerDrop)])
                + Array(medium[mediumStart..<(mediumStart + mediumPerDrop)])
            drops.append(prepare(day: day, questions: picked))
        }
        return drops
    }

    private static func prepare(day: Int, questions: [TriviaQuestion]) -> PreparedDrop {
        let letters = GamificationRules.answerLetters
        var shown: [DailyDropQuestion] = []
        var answers: [String] = []
        var hints: [[String]] = []

        for (index, question) in questions.enumerated() {
            let options = ([question.correctAnswer] + question.wrongAnswers).shuffled()
            let correct = options.firstIndex(of: question.correctAnswer) ?? 0
            let wrong = letters.indices.filter { $0 != correct }.shuffled().prefix(2)
            shown.append(DailyDropQuestion(id: index, category: "Video games", prompt: question.prompt, options: options))
            answers.append(letters[correct])
            hints.append(wrong.sorted().map { letters[$0] })
        }
        return PreparedDrop(day: day, questions: shown, answers: answers, hints: hints)
    }
}

/// The admin tool that connects the Daily Drop to the Open Trivia DB API.
/// The security rules allow these writes only for accounts with the `admin` claim.
final class QuestionBankStore: ObservableObject {
    enum Phase: Equatable {
        case idle
        case downloading(found: Int, needed: Int)
        case publishing
    }

    @Published private(set) var readyDays: Set<Int> = []
    @Published private(set) var isLoaded = false
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var message: String?
    @Published private(set) var errorMessage: String?

    private let database = Firestore.firestore()
    private var usedPrompts: Set<String> = []

    /// Firestore allows 500 writes in a batch, and each day needs five.
    private let daysPerBatch = 30

    var isWorking: Bool { phase != .idle }

    /// How many days in a row are ready, starting today.
    func daysInARow(from today: Int) -> Int {
        var day = today
        while readyDays.contains(day) { day += 1 }
        return day - today
    }

    func load() async {
        do {
            let snapshot = try await database.collection("dailyDropSets").getDocuments(source: .server)
            var days: Set<Int> = []
            var prompts: Set<String> = []
            for document in snapshot.documents {
                let data = document.data()
                if let day = FirestoreValue.int(data["day"]) { days.insert(day) }
                for question in data["questions"] as? [[String: Any]] ?? [] {
                    if let prompt = question["prompt"] as? String { prompts.insert(prompt) }
                }
            }
            readyDays = days
            usedPrompts = prompts
            isLoaded = true
            errorMessage = nil
        } catch {
            errorMessage = error.friendlyDescription(action: "load the question bank")
        }
    }

    /// Downloads new questions from the API and publishes them for the next days without questions.
    func importDays(_ count: Int) async {
        guard !isWorking else { return }
        phase = .downloading(found: 0, needed: count * GamificationRules.questionsPerDrop)
        message = nil
        errorMessage = nil
        defer { phase = .idle }

        await load()
        guard errorMessage == nil else { return }

        do {
            let today = GamificationRules.dropDay(for: Date())
            var days: [Int] = []
            var day = today
            while days.count < count {
                if !readyDays.contains(day) { days.append(day) }
                day += 1
            }

            let token = try await TriviaAPIService.shared.requestToken()
            var fresh = usedPrompts
            let easy = try await download(count * QuestionBankBuilder.easyPerDrop, .easy, token: token,
                                          alreadyFound: 0, excluding: &fresh)
            let medium = try await download(count * QuestionBankBuilder.mediumPerDrop, .medium, token: token,
                                            alreadyFound: easy.count, excluding: &fresh)

            let drops = QuestionBankBuilder.build(days: days, easy: easy, medium: medium)
            guard !drops.isEmpty else { throw TriviaAPIError.noMoreQuestions }

            phase = .publishing
            for start in stride(from: 0, to: drops.count, by: daysPerBatch) {
                try await publish(Array(drops[start..<min(start + daysPerBatch, drops.count)]))
            }
            await load()
            message = "Added \(drops.count * GamificationRules.questionsPerDrop) new questions for \(drops.count) days."
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.friendlyDescription(action: "import questions")
        }
    }

    private func download(_ needed: Int, _ difficulty: TriviaDifficulty, token: String,
                          alreadyFound: Int, excluding used: inout Set<String>) async throws -> [TriviaQuestion] {
        let total = needed * GamificationRules.questionsPerDrop
            / (difficulty == .easy ? QuestionBankBuilder.easyPerDrop : QuestionBankBuilder.mediumPerDrop)
        var found: [TriviaQuestion] = []
        while found.count < needed {
            do {
                // A few spare questions cover any that repeat or do not fit.
                let batch = try await TriviaAPIService.shared.fetchQuestions(
                    amount: needed - found.count + 5, difficulty: difficulty, token: token
                )
                for question in batch where found.count < needed && QuestionBankBuilder.isUsable(question) {
                    if used.insert(question.prompt).inserted { found.append(question) }
                }
            } catch TriviaAPIError.noMoreQuestions {
                // Publish what was found instead of failing the whole import.
                break
            }
            phase = .downloading(found: alreadyFound + found.count, needed: total)
        }
        return found
    }

    /// Questions, answer keys and hints of a day are saved together or not at all.
    private func publish(_ drops: [PreparedDrop]) async throws {
        let batch = database.batch()
        for drop in drops {
            let id = GamificationRules.documentID(forDay: drop.day)
            let key = database.collection("dailyDropKeys").document(id)
            batch.setData([
                "day": drop.day,
                "source": "Open Trivia DB",
                "questions": drop.questions.map(\.fields),
                "createdAt": FieldValue.serverTimestamp()
            ], forDocument: database.collection("dailyDropSets").document(id))
            batch.setData(["answers": drop.answers], forDocument: key)
            for (index, letters) in drop.hints.enumerated() {
                batch.setData(["remove": letters], forDocument: key.collection("hints").document(String(index)))
            }
        }
        try await batch.commit()
    }
}
