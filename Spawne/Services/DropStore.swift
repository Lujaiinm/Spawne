import Combine
import Foundation
import SwiftUI
import FirebaseAuth
import FirebaseFirestore

// MARK: - Store errors

nonisolated enum DropStoreError: LocalizedError {
    case notReady
    case alreadyPlayed
    case alreadyScored
    case insufficientPoints
    case alreadyOwned
    case notOwned
    case invalidReward
    case transactionFailed
    case invalidAnswer
    case dayChanged
    case dateUnavailable
    case clockMismatch
    case answerKeyUnavailable
    case rewardInProgress
    case shieldLimitReached

    var errorDescription: String? {
        switch self {
        case .notReady:
            return "Your Spawne account is still loading. Please try again in a moment."
        case .alreadyPlayed:
            return "You have already completed today's Daily Drop. Come back tomorrow."
        case .alreadyScored:
            return "This Daily Drop has already been scored."
        case .insufficientPoints:
            return "You do not have enough Spawne Points for this."
        case .alreadyOwned:
            return "You already own this reward."
        case .notOwned:
            return "You need to unlock this reward before equipping it."
        case .invalidReward:
            return "This reward is not available. Please refresh and try again."
        case .transactionFailed:
            return "The update could not be confirmed. Please try again."
        case .invalidAnswer:
            return "Answer all three questions before locking in."
        case .dayChanged:
            return "A new Daily Drop is available. Please answer the new questions."
        case .dateUnavailable:
            return "Your last Daily Drop was recorded on a later day. Check your device date and time."
        case .clockMismatch:
            return "Spawne's server did not accept today's date from this device. Turn on Settings > General > Date & Time > Set Automatically, then try again."
        case .answerKeyUnavailable:
            return "Today's answers are not available yet. Your answers are saved and will be scored automatically."
        case .rewardInProgress:
            return "A reward update is already in progress."
        case .shieldLimitReached:
            return "You can hold up to \(GamificationRules.maxShields) Streak Shields."
        }
    }
}

// MARK: - Firestore value helpers

nonisolated enum FirestoreValue {
    /// Firestore returns numbers as NSNumber; accept whole numbers only.
    static func int(_ value: Any?) -> Int? {
        if let number = value as? NSNumber {
            let double = number.doubleValue
            guard double.rounded() == double else { return nil }
            return number.intValue
        }
        return value as? Int
    }
}

// MARK: - Daily Drop record

/// One day's Daily Drop, stored at `users/{uid}/dailyDrops/{day}`.
/// Created with the locked answers, then scored once against the server's answer key.
nonisolated struct DailyDropRecord: Equatable {
    let day: Int
    let answers: [String]
    let scored: Bool
    let correct: [Bool]
    let correctCount: Int
    let score: Int
    let streak: Int
    let multiplier: Int
    let shieldUsed: Bool

    init(day: Int, answers: [String], scored: Bool = false, correct: [Bool] = [], correctCount: Int = 0,
         score: Int = 0, streak: Int = 0, multiplier: Int = 100, shieldUsed: Bool = false) {
        self.day = day
        self.answers = answers
        self.scored = scored
        self.correct = correct
        self.correctCount = correctCount
        self.score = score
        self.streak = streak
        self.multiplier = multiplier
        self.shieldUsed = shieldUsed
    }

    init?(data: [String: Any]) {
        guard let day = FirestoreValue.int(data["day"]),
              let answers = data["answers"] as? [String] else { return nil }
        self.init(
            day: day,
            answers: answers,
            scored: data["scored"] as? Bool ?? false,
            correct: data["correct"] as? [Bool] ?? [],
            correctCount: FirestoreValue.int(data["correctCount"]) ?? 0,
            score: FirestoreValue.int(data["score"]) ?? 0,
            streak: FirestoreValue.int(data["streak"]) ?? 0,
            multiplier: FirestoreValue.int(data["multiplier"]) ?? 100,
            shieldUsed: data["shieldUsed"] as? Bool ?? false
        )
    }

    var isPerfect: Bool { scored && correctCount == GamificationRules.questionsPerDrop }
}

// MARK: - Daily Drop and rewards store

/// Shared state for F7 (Daily Drop and streaks) and F8 (points and rewards).
///
/// The app never decides how many points a player has. Every balance change is a
/// Firestore transaction that the security rules in `firebase/gamification.rules.fragment`
/// re-check on the server: the day comes from the server clock, the answers are compared
/// with a server-only key, and prices come from the rules, not from this file.
@MainActor
final class DropStore: ObservableObject {
    static let shared = DropStore()

    private let database = Firestore.firestore()
    private var userListener: ListenerRegistration?
    private var historyListener: ListenerRegistration?
    private var hasStarted = false
    private var session = UUID()
    private var scoringDays: Set<Int> = []
    private var keyRequests: Set<Int> = []
    var accountSessionID: UUID { session }

    /// How many days of history to keep in memory (enough for the 4-week calendar).
    private let historyWindow = 35

    @Published private(set) var today = GamificationRules.dropDay(for: Date())

    @Published private(set) var points = 0
    @Published private(set) var recordedStreak = 0
    @Published private(set) var bestStreakCount = 0
    @Published private(set) var lastDropDay: Int?
    @Published private(set) var streakShields = 0
    @Published private(set) var dropsPlayed = 0
    @Published private(set) var perfectDrops = 0
    @Published private(set) var totalCorrect = 0
    @Published private(set) var claimedRewards: Set<String> = [RewardCatalog.defaultThemeID]
    @Published private(set) var equippedThemeID = RewardCatalog.defaultThemeID

    @Published private(set) var history: [Int: DailyDropRecord] = [:]
    /// Answer keys the server has revealed (only after this player's answers were locked).
    @Published private(set) var revealedKeys: [Int: [String]] = [:]
    /// The last day this device scored, used to play the result animation once.
    @Published private(set) var latestScoredDay: Int?

    @Published private(set) var isLoading = false
    @Published private(set) var isReady = false
    @Published private(set) var isSubmitting = false
    @Published private(set) var isUpdatingReward = false
    @Published var issue: String?

    private init() {}

    // MARK: Derived state

    var theme: RewardTheme { RewardCatalog.theme(for: equippedThemeID) }

    /// The first colour is used by the app's tab bar tint.
    var palette: [Color] { [PT.accent, PT.highlight] }

    var todaysQuestions: [DailyDropQuestion] { DailyDropBank.questions(forDay: today) }
    var todayRecord: DailyDropRecord? { history[today] }

    var hasPlayedToday: Bool {
        todayRecord != nil || (lastDropDay ?? Int.min) >= today
    }

    var canPlayToday: Bool {
        isReady && !hasPlayedToday && GamificationRules.canPlay(lastDropDay: lastDropDay, today: today)
    }

    var streakState: GamificationRules.StreakState {
        GamificationRules.streakState(lastDropDay: lastDropDay, recordedStreak: recordedStreak,
                                      shields: streakShields, today: today)
    }

    /// The streak shown to the player. A missed day without a shield shows 0.
    var streakCount: Int {
        GamificationRules.activeStreak(lastDropDay: lastDropDay, recordedStreak: recordedStreak,
                                       shields: streakShields, today: today)
    }

    /// What today's Drop will do to the streak (used to preview the multiplier).
    var nextStreakOutcome: GamificationRules.StreakOutcome {
        GamificationRules.streakOutcome(lastDropDay: lastDropDay, previousStreak: recordedStreak,
                                        shields: streakShields, day: today)
    }

    var currentMultiplier: Int {
        hasPlayedToday
            ? (todayRecord?.multiplier ?? GamificationRules.multiplierPercent(streak: streakCount))
            : GamificationRules.multiplierPercent(streak: nextStreakOutcome.streak)
    }

    /// Paid themes only; the free default theme does not count as a purchase.
    var purchasedThemeCount: Int {
        claimedRewards.filter { $0 != RewardCatalog.defaultThemeID && RewardCatalog.isKnown($0) }.count
    }

    // MARK: Startup and listening

    func start() {
        refreshDay()
        guard !hasStarted else { return }
        hasStarted = true
        let token = session
        Task { await connect(session: token) }
    }

    func endAccountSession() {
        session = UUID()
        userListener?.remove()
        historyListener?.remove()
        userListener = nil
        historyListener = nil
        hasStarted = false
        scoringDays = []
        keyRequests = []
        isLoading = false
        isReady = false
        isSubmitting = false
        isUpdatingReward = false
        issue = nil
        history = [:]
        revealedKeys = [:]
        latestScoredDay = nil
        applyUser([:])
        ThemeManager.shared.reset()
    }

    func retry() {
        endAccountSession()
        start()
    }

    /// Re-evaluates the Spawne day while active and when returning to the app.
    func refreshDay(now: Date = Date()) {
        let day = GamificationRules.dropDay(for: now)
        guard day != today else { return }
        today = day
        resumePendingWork()
    }

    private func connect(session token: UUID) async {
        guard session == token else { return }
        isLoading = true
        defer { if session == token { isLoading = false } }

        do {
            let userReference = try await userDocument()
            let snapshot = try await userReference.getDocument()
            guard session == token, AuthService.shared.currentUserId == userReference.documentID else { return }

            // Scoring updates the user document, so make sure it exists first.
            // This field is not protected by the rules, so creating it is always allowed.
            if !snapshot.exists {
                try await userReference.setData(
                    ["gamificationStartedAt": FieldValue.serverTimestamp()],
                    merge: true
                )
            }
            applyUser(snapshot.data() ?? [:])

            userListener?.remove()
            userListener = userReference.addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor in
                    guard let self, self.session == token,
                          AuthService.shared.currentUserId == userReference.documentID else { return }
                    if let error {
                        self.issue = "Could not sync your Spawne progress: \(error.localizedDescription)"
                        return
                    }
                    guard let snapshot else { return }
                    self.applyUser(snapshot.data() ?? [:])
                }
            }

            historyListener?.remove()
            historyListener = userReference.collection("dailyDrops")
                .whereField("day", isGreaterThanOrEqualTo: today - historyWindow)
                .addSnapshotListener { [weak self] snapshot, error in
                    Task { @MainActor in
                        guard let self, self.session == token,
                              AuthService.shared.currentUserId == userReference.documentID else { return }
                        if let error {
                            self.issue = "Could not load your Daily Drop history: \(error.localizedDescription)"
                            return
                        }
                        guard let snapshot else { return }
                        self.applyHistory(snapshot.documents.compactMap { DailyDropRecord(data: $0.data()) })
                    }
                }

            isReady = true
            resumePendingWork()
        } catch {
            guard session == token else { return }
            issue = "Could not load your Spawne progress: \(error.localizedDescription)"
            hasStarted = false
        }
    }

    private func userDocument() async throws -> DocumentReference {
        let uid = try await AuthService.shared.signInIfNeeded()
        return database.collection("users").document(uid)
    }

    private func claimDocument(_ user: DocumentReference, day: Int) -> DocumentReference {
        user.collection("dailyDrops").document(GamificationRules.documentID(forDay: day))
    }

    private func keyDocument(day: Int) -> DocumentReference {
        database.collection("dailyDropKeys").document(String(GamificationRules.slot(forDay: day)))
    }

    private func applyUser(_ data: [String: Any]) {
        points = FirestoreValue.int(data["points"]) ?? 0
        recordedStreak = max(FirestoreValue.int(data["streakCount"]) ?? 0, 0)
        bestStreakCount = max(FirestoreValue.int(data["bestStreakCount"]) ?? 0, recordedStreak)
        lastDropDay = FirestoreValue.int(data["lastDropDay"])
        streakShields = FirestoreValue.int(data["streakShields"]) ?? 0
        dropsPlayed = FirestoreValue.int(data["dropsPlayed"]) ?? 0
        perfectDrops = FirestoreValue.int(data["perfectDrops"]) ?? 0
        totalCorrect = FirestoreValue.int(data["totalCorrect"]) ?? 0

        var owned = Set(data["claimedRewards"] as? [String] ?? [])
        owned.insert(RewardCatalog.defaultThemeID)
        claimedRewards = owned

        let cosmetics = data["equippedCosmetics"] as? [String: Any]
        let savedThemeID = cosmetics?["theme"] as? String ?? RewardCatalog.defaultThemeID
        equippedThemeID = owned.contains(savedThemeID) && RewardCatalog.isKnown(savedThemeID)
            ? savedThemeID
            : RewardCatalog.defaultThemeID
        ThemeManager.shared.apply(equippedID: equippedThemeID)
    }

    private func applyHistory(_ records: [DailyDropRecord]) {
        var updated: [Int: DailyDropRecord] = [:]
        for record in records { updated[record.day] = record }
        history = updated
        resumePendingWork()
    }

    /// Finishes anything interrupted earlier, for example if the app closed between
    /// locking the answers and scoring them, and reveals answers for today's result.
    private func resumePendingWork() {
        guard isReady else { return }

        let pending = history.values
            .filter { !$0.scored && $0.day >= today - 1 }
            .map(\.day)
            .sorted()
        if !pending.isEmpty, scoringDays.isEmpty {
            let token = session
            Task {
                for day in pending {
                    do {
                        try await score(day: day)
                    } catch {
                        guard session == token, !(error is CancellationError) else { return }
                        issue = error.localizedDescription
                        return
                    }
                }
            }
        }

        for day in [today - 1, today] where history[day]?.scored == true && revealedKeys[day] == nil {
            requestKey(day: day)
        }
    }

    private func requestKey(day: Int) {
        guard !keyRequests.contains(day) else { return }
        keyRequests.insert(day)
        let token = session
        Task {
            defer { if session == token { keyRequests.remove(day) } }
            guard let key = try? await fetchKey(day: day), session == token else { return }
            revealedKeys[day] = key
        }
    }

    private func fetchKey(day: Int) async throws -> [String] {
        let snapshot = try await keyDocument(day: day).getDocument(source: .server)
        guard let key = snapshot.data()?["answers"] as? [String],
              key.count == GamificationRules.questionsPerDrop else {
            throw DropStoreError.answerKeyUnavailable
        }
        return key
    }

    // MARK: F7 - Daily Drop

    /// Step 1 locks the answers on the server (one document per Spawne day, create-only).
    /// Step 2 reads the answer key, which the server reveals only after step 1, and scores
    /// the day in a single transaction that the security rules re-check.
    func submitDailyDrop(answers: [String], forDay day: Int) async throws {
        refreshDay()
        guard isReady else { throw DropStoreError.notReady }
        guard day == today else { throw DropStoreError.dayChanged }
        guard !hasPlayedToday, !isSubmitting else { throw DropStoreError.alreadyPlayed }
        guard GamificationRules.canPlay(lastDropDay: lastDropDay, today: today) else {
            throw DropStoreError.dateUnavailable
        }
        guard GamificationRules.isValidAnswerSet(answers) else { throw DropStoreError.invalidAnswer }

        let token = session
        isSubmitting = true
        defer { if session == token { isSubmitting = false } }

        // Yesterday's Drop must be scored first, or today's streak would be wrong.
        if let yesterday = history[day - 1], !yesterday.scored {
            try await score(day: day - 1)
        }

        let user = try await userDocument()
        guard session == token else { throw CancellationError() }
        let claim = claimDocument(user, day: day)

        do {
            try await claim.setData([
                "day": day,
                "answers": answers,
                "createdAt": FieldValue.serverTimestamp(),
                "scored": false
            ])
        } catch {
            guard session == token else { throw CancellationError() }
            if (try? await claim.getDocument(source: .server).exists) == true {
                throw DropStoreError.alreadyPlayed
            }
            let nsError = error as NSError
            if nsError.domain == FirestoreErrorDomain,
               nsError.code == FirestoreErrorCode.Code.permissionDenied.rawValue {
                throw DropStoreError.clockMismatch
            }
            throw error
        }

        guard session == token else { throw CancellationError() }
        if history[day] == nil {
            history[day] = DailyDropRecord(day: day, answers: answers)
        }
        try await score(day: day)
    }

    private func score(day: Int) async throws {
        guard !scoringDays.contains(day) else { return }
        let token = session
        scoringDays.insert(day)
        defer { if session == token { scoringDays.remove(day) } }

        let user = try await userDocument()
        let claim = claimDocument(user, day: day)
        let key = try await fetchKey(day: day)
        guard session == token else { throw CancellationError() }
        revealedKeys[day] = key

        let result = try await database.runTransaction { @Sendable transaction, errorPointer -> Any? in
            do {
                let userSnapshot = try transaction.getDocument(user)
                let claimSnapshot = try transaction.getDocument(claim)

                guard let claimData = claimSnapshot.data(),
                      let answers = claimData["answers"] as? [String] else {
                    errorPointer?.pointee = DropStoreError.transactionFailed as NSError
                    return nil
                }
                guard claimData["scored"] as? Bool == false else {
                    errorPointer?.pointee = DropStoreError.alreadyScored as NSError
                    return nil
                }
                guard let correct = GamificationRules.correctness(answers: answers, key: key) else {
                    errorPointer?.pointee = DropStoreError.invalidAnswer as NSError
                    return nil
                }

                let data = userSnapshot.data() ?? [:]
                let lastDay = FirestoreValue.int(data["lastDropDay"])
                guard GamificationRules.canPlay(lastDropDay: lastDay, today: day) else {
                    errorPointer?.pointee = DropStoreError.dateUnavailable as NSError
                    return nil
                }

                let outcome = GamificationRules.streakOutcome(
                    lastDropDay: lastDay,
                    previousStreak: FirestoreValue.int(data["streakCount"]) ?? 0,
                    shields: FirestoreValue.int(data["streakShields"]) ?? 0,
                    day: day
                )
                let correctCount = correct.filter { $0 }.count
                let multiplier = GamificationRules.multiplierPercent(streak: outcome.streak)
                let score = GamificationRules.score(correctCount: correctCount, streak: outcome.streak)
                let isPerfect = correctCount == GamificationRules.questionsPerDrop

                let points = (FirestoreValue.int(data["points"]) ?? 0) + score
                let best = max(FirestoreValue.int(data["bestStreakCount"]) ?? 0, outcome.streak)
                let played = (FirestoreValue.int(data["dropsPlayed"]) ?? 0) + 1
                let perfect = (FirestoreValue.int(data["perfectDrops"]) ?? 0) + (isPerfect ? 1 : 0)
                let totalCorrect = (FirestoreValue.int(data["totalCorrect"]) ?? 0) + correctCount

                transaction.updateData([
                    "scored": true,
                    "correct": correct,
                    "correctCount": correctCount,
                    "score": score,
                    "streak": outcome.streak,
                    "multiplier": multiplier,
                    "shieldUsed": outcome.shieldUsed,
                    "scoredAt": FieldValue.serverTimestamp()
                ], forDocument: claim)

                transaction.updateData([
                    "points": points,
                    "streakCount": outcome.streak,
                    "bestStreakCount": best,
                    "lastDropDay": day,
                    "streakShields": outcome.shieldsAfter,
                    "dropsPlayed": played,
                    "perfectDrops": perfect,
                    "totalCorrect": totalCorrect,
                    "updatedAt": FieldValue.serverTimestamp()
                ], forDocument: user)

                return [
                    "answers": answers,
                    "correct": correct,
                    "correctCount": correctCount,
                    "score": score,
                    "streak": outcome.streak,
                    "multiplier": multiplier,
                    "shieldUsed": outcome.shieldUsed,
                    "points": points,
                    "best": best,
                    "shields": outcome.shieldsAfter,
                    "played": played,
                    "perfect": perfect,
                    "totalCorrect": totalCorrect
                ] as [String: Any]
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }

        guard session == token, AuthService.shared.currentUserId == user.documentID else { return }
        guard let values = result as? [String: Any],
              let answers = values["answers"] as? [String],
              let correct = values["correct"] as? [Bool],
              let correctCount = values["correctCount"] as? Int,
              let score = values["score"] as? Int,
              let streak = values["streak"] as? Int,
              let multiplier = values["multiplier"] as? Int,
              let shieldUsed = values["shieldUsed"] as? Bool,
              let points = values["points"] as? Int,
              let best = values["best"] as? Int,
              let shields = values["shields"] as? Int,
              let played = values["played"] as? Int,
              let perfect = values["perfect"] as? Int,
              let totalCorrect = values["totalCorrect"] as? Int else {
            throw DropStoreError.transactionFailed
        }

        history[day] = DailyDropRecord(
            day: day, answers: answers, scored: true, correct: correct, correctCount: correctCount,
            score: score, streak: streak, multiplier: multiplier, shieldUsed: shieldUsed
        )
        self.points = points
        recordedStreak = streak
        bestStreakCount = best
        lastDropDay = day
        streakShields = shields
        dropsPlayed = played
        perfectDrops = perfect
        self.totalCorrect = totalCorrect
        if day == today { latestScoredDay = day }
    }

    // MARK: F8 - Rewards

    func purchaseReward(_ reward: RewardTheme) async throws {
        guard isReady else { throw DropStoreError.notReady }
        guard !isUpdatingReward else { throw DropStoreError.rewardInProgress }
        guard let catalogReward = RewardCatalog.all.first(where: { $0.id == reward.id }),
              !catalogReward.isFree else {
            throw DropStoreError.invalidReward
        }

        let token = session
        isUpdatingReward = true
        defer { if session == token { isUpdatingReward = false } }
        let reference = try await userDocument()
        guard session == token else { throw CancellationError() }
        let rewardID = catalogReward.id
        let rewardCost = catalogReward.cost
        let defaultID = RewardCatalog.defaultThemeID

        let result = try await database.runTransaction { @Sendable transaction, errorPointer -> Any? in
            do {
                let data = try transaction.getDocument(reference).data() ?? [:]
                // The server compares this list with the stored one, so start from
                // exactly what is stored (no default entry added here).
                var owned = data["claimedRewards"] as? [String] ?? []

                if GamificationRules.ownsReward(rewardID, ownedIDs: owned, defaultID: defaultID) {
                    errorPointer?.pointee = DropStoreError.alreadyOwned as NSError
                    return nil
                }
                guard let remaining = GamificationRules.balanceAfterPurchase(
                    currentPoints: FirestoreValue.int(data["points"]) ?? 0,
                    rewardCost: rewardCost
                ) else {
                    errorPointer?.pointee = DropStoreError.insufficientPoints as NSError
                    return nil
                }

                owned.append(rewardID)
                transaction.updateData([
                    "points": remaining,
                    "claimedRewards": owned,
                    "updatedAt": FieldValue.serverTimestamp()
                ], forDocument: reference)
                return ["points": remaining, "claimedRewards": owned] as [String: Any]
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }

        guard session == token, AuthService.shared.currentUserId == reference.documentID else { return }
        guard let values = result as? [String: Any],
              let remaining = values["points"] as? Int,
              let owned = values["claimedRewards"] as? [String] else {
            throw DropStoreError.transactionFailed
        }
        points = remaining
        claimedRewards = Set(owned).union([RewardCatalog.defaultThemeID])
    }

    /// A Streak Shield protects the streak if exactly one day is missed.
    func purchaseStreakShield() async throws {
        guard isReady else { throw DropStoreError.notReady }
        guard !isUpdatingReward else { throw DropStoreError.rewardInProgress }

        let token = session
        isUpdatingReward = true
        defer { if session == token { isUpdatingReward = false } }
        let reference = try await userDocument()
        guard session == token else { throw CancellationError() }

        let result = try await database.runTransaction { @Sendable transaction, errorPointer -> Any? in
            do {
                let data = try transaction.getDocument(reference).data() ?? [:]
                let shields = FirestoreValue.int(data["streakShields"]) ?? 0
                guard shields < GamificationRules.maxShields else {
                    errorPointer?.pointee = DropStoreError.shieldLimitReached as NSError
                    return nil
                }
                guard let remaining = GamificationRules.balanceAfterPurchase(
                    currentPoints: FirestoreValue.int(data["points"]) ?? 0,
                    rewardCost: GamificationRules.shieldCost
                ) else {
                    errorPointer?.pointee = DropStoreError.insufficientPoints as NSError
                    return nil
                }
                transaction.updateData([
                    "points": remaining,
                    "streakShields": shields + 1,
                    "updatedAt": FieldValue.serverTimestamp()
                ], forDocument: reference)
                return ["points": remaining, "shields": shields + 1] as [String: Any]
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }

        guard session == token, AuthService.shared.currentUserId == reference.documentID else { return }
        guard let values = result as? [String: Any],
              let remaining = values["points"] as? Int,
              let shields = values["shields"] as? Int else {
            throw DropStoreError.transactionFailed
        }
        points = remaining
        streakShields = shields
    }

    func equipReward(_ reward: RewardTheme) async throws {
        guard isReady else { throw DropStoreError.notReady }
        guard !isUpdatingReward else { throw DropStoreError.rewardInProgress }
        guard RewardCatalog.isKnown(reward.id) else { throw DropStoreError.invalidReward }
        guard claimedRewards.contains(reward.id) else { throw DropStoreError.notOwned }

        let token = session
        isUpdatingReward = true
        defer { if session == token { isUpdatingReward = false } }
        let reference = try await userDocument()
        guard session == token else { throw CancellationError() }

        // updateData replaces the whole map, so no stale cosmetic keys are kept.
        // The rules check ownership again on the server.
        try await reference.updateData([
            "equippedCosmetics": ["theme": reward.id],
            "updatedAt": FieldValue.serverTimestamp()
        ])

        guard session == token, AuthService.shared.currentUserId == reference.documentID else { return }
        equippedThemeID = reward.id
        ThemeManager.shared.apply(equippedID: reward.id)
    }
}
