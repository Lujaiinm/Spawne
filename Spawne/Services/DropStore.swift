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
    case powerUpLimitReached
    case powerUpUnavailable
    case questionsChanged
    case goalNotReached
    case alreadyClaimed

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
            return "Spawne's server did not accept this Drop. If your date is wrong, turn on Settings > General > Date & Time > Set Automatically, then try again."
        case .answerKeyUnavailable:
            return "Today's answers are not available yet. Your answers are saved and will be scored automatically."
        case .rewardInProgress:
            return "A reward update is already in progress."
        case .shieldLimitReached:
            return "You can hold up to \(GamificationRules.maxShields) Streak Shields."
        case .powerUpLimitReached:
            return "You can hold up to \(PowerUp.limit) of each power-up."
        case .powerUpUnavailable:
            return "This power-up can't be used right now. Nothing was taken from you."
        case .questionsChanged:
            return "Today's questions were just updated. Please answer the new ones."
        case .goalNotReached:
            return "You haven't reached this goal yet."
        case .alreadyClaimed:
            return "You already claimed these points."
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
/// A Second Chance may correct one wrong answer before the day is finished (`revealed`).
nonisolated struct DailyDropRecord: Equatable, Sendable {
    /// Which questions were answered. Saved as text; records from older versions have none.
    nonisolated enum Source: String, Sendable { case api, bank }

    let day: Int
    let answers: [String]
    let scored: Bool
    let correct: [Bool]
    let correctCount: Int
    let score: Int
    let streak: Int
    let multiplier: Int
    let shieldUsed: Bool
    let source: Source?
    let doublePoints: Bool
    let retryQuestion: Int?
    let retryAnswer: String?
    let retryCorrect: Bool
    let revealed: Bool

    init(day: Int, answers: [String], scored: Bool = false, correct: [Bool] = [], correctCount: Int = 0,
         score: Int = 0, streak: Int = 0, multiplier: Int = 100, shieldUsed: Bool = false,
         source: Source? = nil, doublePoints: Bool = false, retryQuestion: Int? = nil,
         retryAnswer: String? = nil, retryCorrect: Bool = false, revealed: Bool = false) {
        self.day = day
        self.answers = answers
        self.scored = scored
        self.correct = correct
        self.correctCount = correctCount
        self.score = score
        self.streak = streak
        self.multiplier = multiplier
        self.shieldUsed = shieldUsed
        self.source = source
        self.doublePoints = doublePoints
        self.retryQuestion = retryQuestion
        self.retryAnswer = retryAnswer
        self.retryCorrect = retryCorrect
        self.revealed = revealed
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
            shieldUsed: data["shieldUsed"] as? Bool ?? false,
            source: (data["source"] as? String).flatMap(Source.init(rawValue:)),
            doublePoints: data["doublePoints"] as? Bool ?? false,
            retryQuestion: FirestoreValue.int(data["retryQuestion"]),
            retryAnswer: data["retryAnswer"] as? String,
            retryCorrect: data["retryCorrect"] as? Bool ?? false,
            revealed: data["revealed"] as? Bool ?? false
        )
    }

    var isPerfect: Bool { scored && correctCount == GamificationRules.questionsPerDrop }
    /// A Second Chance was used but its result is not saved yet.
    var isRetryPending: Bool { retryQuestion != nil && !revealed }
    /// The player can still use a Second Chance, so the correct answers stay hidden.
    var canRetry: Bool { scored && !isPerfect && source != nil && retryQuestion == nil && !revealed }
}

// MARK: - Daily Drop and rewards store

/// Shared state for F7 (Daily Drop and streaks) and F8 (points and rewards).
///
/// The app never decides how many points a player has. Every balance change is a
/// Firestore transaction that the security rules in `firebase/gamification.rules.fragment`
/// re-check on the server: the day comes from the server clock, the answers are compared
/// with a server-only key, and prices come from the rules, not from this file.
/// A power-up is always spent in the same write as its effect, so it can never be lost
/// without working, or work without being paid for.
@MainActor
final class DropStore: ObservableObject {
    static let shared = DropStore()

    private let database = Firestore.firestore()
    private var userListener: ListenerRegistration?
    private var historyListener: ListenerRegistration?
    private var pastPetsListener: ListenerRegistration?
    private var questionsListener: ListenerRegistration?
    private var hintsListener: ListenerRegistration?
    private var syncedPet: PublicPet?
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

    /// Power-ups the player holds (Feature 8).
    @Published private(set) var powerUps: [PowerUp: Int] = [:]
    @Published private(set) var petItems: Set<String> = []
    @Published private(set) var petOutfit: [PetSlot: String] = [:]
    @Published private(set) var pastPets: [PastPet] = []

    /// Achievements whose points were already paid out.
    @Published private(set) var claimedAchievements: Set<String> = []
    /// Days on which the daily login was claimed.
    @Published private(set) var checkIns = 0
    @Published private var dailyGoalsDay: Int?
    @Published private var dailyGoalsDone: [String] = []

    /// Today's questions from the API. `questionSource` is nil until the server has answered.
    @Published private(set) var apiQuestions: [DailyDropQuestion] = []
    @Published private(set) var questionSource: DailyDropRecord.Source?
    /// Shown while today's questions could not be loaded; the store keeps trying.
    @Published private(set) var questionsError: String?
    /// Question index -> the two letters a Hint removed today.
    @Published private(set) var removedOptions: [Int: [String]] = [:]
    @Published private(set) var isUsingPowerUp = false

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

    /// Empty while they load. After playing, always the questions that were really answered.
    var todaysQuestions: [DailyDropQuestion] {
        switch todayRecord.map({ $0.source ?? .bank }) ?? questionSource {
        case .api: return apiQuestions
        case .bank: return DailyDropBank.questions(forDay: today)
        case nil: return []
        }
    }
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

    // MARK: Pet

    /// The pet grows with the streak that is shown, so an ended streak goes back to an egg.
    var petStage: PetStage { PetStage.stage(forStreak: streakCount) }

    func petMood(at date: Date) -> PetMood { PetMood.mood(for: streakState, at: date) }

    /// Pets to remember, newest first. A streak that has just ended is listed straight away;
    /// it is saved for good when the player starts the next one.
    var rememberedPets: [PastPet] {
        guard streakState == .none, let lastDropDay, recordedStreak >= PastPet.minimumDays,
              !pastPets.contains(where: { $0.endedDay == lastDropDay }) else { return pastPets }
        return [PastPet(endedDay: lastDropDay, days: recordedStreak, outfit: petOutfit)] + pastPets
    }

    func held(_ powerUp: PowerUp) -> Int { powerUps[powerUp] ?? 0 }

    /// Paid themes only; the free default theme does not count as a purchase.
    var purchasedThemeCount: Int {
        claimedRewards.filter { $0 != RewardCatalog.defaultThemeID && RewardCatalog.isKnown($0) }.count
    }

    // MARK: Achievements and daily goals

    func progress(of achievement: Achievement) -> Int {
        let value: Int
        switch achievement.stat {
        case .bestStreak: value = bestStreakCount
        case .dropsPlayed: value = dropsPlayed
        case .perfectDrops: value = perfectDrops
        case .totalCorrect: value = totalCorrect
        case .checkIns: value = checkIns
        case .themes: value = purchasedThemeCount
        case .petItems: value = petItems.count
        case .petOutfit: value = petOutfit.count
        }
        return min(value, achievement.goal)
    }

    /// Stays unlocked after it is claimed, even if the pet's outfit changes later.
    func isUnlocked(_ achievement: Achievement) -> Bool {
        claimedAchievements.contains(achievement.id) || progress(of: achievement) >= achievement.goal
    }

    func canClaim(_ achievement: Achievement) -> Bool {
        isReady && !claimedAchievements.contains(achievement.id) && isUnlocked(achievement)
    }

    func isClaimed(_ goal: DailyGoal) -> Bool {
        dailyGoalsDay == today && dailyGoalsDone.contains(goal.rawValue)
    }

    func isReached(_ goal: DailyGoal) -> Bool {
        switch goal {
        case .login: return isReady
        case .play: return lastDropDay == today
        case .twoRight: return (todayRecord?.correctCount ?? 0) >= 2
        case .allDone: return isClaimed(.login) && isClaimed(.play) && isClaimed(.twoRight)
        }
    }

    func canClaim(_ goal: DailyGoal) -> Bool {
        isReady && !isClaimed(goal) && isReached(goal)
    }

    /// Shown next to the link, so the player knows something is waiting.
    var claimableCount: Int {
        AchievementCatalog.all.filter { canClaim($0) }.count + DailyGoal.allCases.filter { canClaim($0) }.count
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
        pastPetsListener?.remove()
        pastPetsListener = nil
        stopWatchingDay()
        syncedPet = nil
        pastPets = []
        isUsingPowerUp = false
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
        // Not when the app is only starting up: the saved reminder must survive that.
        if AuthService.shared.currentUserId == nil { StreakReminderService.shared.signOut() }
    }

    func retry() {
        endAccountSession()
        start()
    }

    /// Re-evaluates the Spawne day while active and when returning to the app.
    func refreshDay(now: Date = Date()) {
        let day = GamificationRules.dropDay(for: now)
        guard day != today else {
            // Tries again if today's questions could not be loaded earlier.
            if isReady { watchDay() }
            return
        }
        today = day
        stopWatchingDay()
        if isReady { watchDay() }
        updateReminder()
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
            userListener = userReference.addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, error in
                Task { @MainActor in
                    guard let self, self.session == token,
                          AuthService.shared.currentUserId == userReference.documentID else { return }
                    if let error {
                        self.issue = "Could not sync your Spawne progress: \(error.localizedDescription)"
                        return
                    }
                    guard let snapshot else { return }
                    let data = snapshot.data() ?? [:]
                    self.applyUser(data)
                    // The rules compare the public pet with the saved streak, so wait for the server.
                    if !snapshot.metadata.hasPendingWrites, !snapshot.metadata.isFromCache {
                        self.syncPublicPet(data, user: userReference, session: token)
                    }
                }
            }

            historyListener?.remove()
            historyListener = userReference.collection("dailyDrops")
                .whereField("day", isGreaterThanOrEqualTo: today - historyWindow)
                .addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, error in
                    Task { @MainActor in
                        guard let self, self.session == token,
                              AuthService.shared.currentUserId == userReference.documentID else { return }
                        if let error {
                            self.issue = "Could not load your Daily Drop history: \(error.localizedDescription)"
                            return
                        }
                        guard let snapshot else { return }
                        // Answers still on their way to the server cannot be scored yet.
                        self.applyHistory(snapshot.documents.compactMap { DailyDropRecord(data: $0.data()) },
                                          isSaved: !snapshot.metadata.hasPendingWrites)
                    }
                }

            pastPetsListener?.remove()
            pastPetsListener = userReference.collection("pastPets")
                .order(by: "endedDay", descending: true)
                .limit(to: 20)
                .addSnapshotListener { [weak self] snapshot, _ in
                    let pets = snapshot?.documents.compactMap { PastPet(data: $0.data()) }
                    Task { @MainActor in
                        guard let self, self.session == token, let pets else { return }
                        self.pastPets = pets
                    }
                }

            isReady = true
            watchDay()
            updateReminder()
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

    private func keyDocument(day: Int, source: DailyDropRecord.Source?) -> DocumentReference {
        let id = source == .api ? day : GamificationRules.slot(forDay: day)
        return database.collection("dailyDropKeys").document(String(id))
    }

    // MARK: Today's questions and hints

    private func stopWatchingDay() {
        questionsListener?.remove()
        hintsListener?.remove()
        questionsListener = nil
        hintsListener = nil
        apiQuestions = []
        questionSource = nil
        questionsError = nil
        removedOptions = [:]
    }

    /// Loads today's API questions, or falls back to the built-in bank if the server has none.
    private func watchDay() {
        guard questionsListener == nil, let uid = AuthService.shared.currentUserId else { return }
        let token = session
        let day = today
        let id = GamificationRules.documentID(forDay: day)

        questionsListener = database.collection("dailyDropSets").document(id)
            .addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, error in
                Task { @MainActor in
                    guard let self, self.session == token, self.today == day else { return }
                    if let error {
                        // Also happens for a moment at midnight if this phone's clock is slightly
                        // ahead of the server. `refreshDay` runs every few seconds and tries again.
                        self.questionsError = error.friendlyDescription(action: "load today's questions")
                        self.questionsListener = nil
                        return
                    }
                    guard let snapshot else { return }
                    if let data = snapshot.data() {
                        let questions = (data["questions"] as? [[String: Any]] ?? []).enumerated()
                            .compactMap { DailyDropQuestion(id: $0.offset, data: $0.element) }
                        guard questions.count == GamificationRules.questionsPerDrop else {
                            self.questionsError = "Today's questions could not be read. Please try again later."
                            return
                        }
                        self.questionsError = nil
                        if self.apiQuestions != questions { self.apiQuestions = questions }
                        self.questionSource = .api
                    } else if !snapshot.metadata.isFromCache {
                        self.questionsError = nil
                        self.questionSource = .bank
                    }
                }
            }

        hintsListener?.remove()
        hintsListener = database.collection("users").document(uid).collection("dropHints").document(id)
            .addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, _ in
                Task { @MainActor in
                    guard let self, self.session == token, self.today == day,
                          let snapshot, !snapshot.metadata.hasPendingWrites else { return }
                    let used = (snapshot.data()?["questions"] as? [Any] ?? []).compactMap { FirestoreValue.int($0) }
                    if !snapshot.metadata.isFromCache, !snapshot.exists { self.removedOptions = [:] }
                    await self.loadHints(for: used, day: day, session: token)
                }
            }
    }

    private func loadHints(for questions: [Int], day: Int, session token: UUID) async {
        for question in questions where removedOptions[question] == nil {
            let reference = keyDocument(day: day, source: .api).collection("hints").document(String(question))
            // The Hint is already paid for, so a short connection problem gets a second try.
            for _ in 0..<2 {
                let letters = try? await reference.getDocument(source: .server).data()?["remove"] as? [String]
                guard session == token, today == day else { return }
                if let letters {
                    removedOptions[question] = letters
                    break
                }
            }
        }
    }

    // MARK: Reminder and public pet

    private func updateReminder() {
        guard isReady else { return }
        StreakReminderService.shared.update(.init(
            days: recordedStreak, lastDropDay: lastDropDay, shields: streakShields
        ))
    }

    /// Copies the streak fields to `playerPets/{uid}`, the only streak document other players can read.
    private func syncPublicPet(_ data: [String: Any], user: DocumentReference, session token: UUID) {
        let pet = PublicPet(data: data)
        guard FirestoreValue.int(data["lastDropDay"]) != nil, pet != syncedPet else { return }
        syncedPet = pet
        let reference = database.collection("playerPets").document(user.documentID)
        Task {
            do {
                try await reference.setData(pet.fields)
            } catch {
                // The next change to the player document tries again.
                if session == token, syncedPet == pet { syncedPet = nil }
            }
        }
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

        powerUps = PowerUp.held(in: data)
        petItems = Set(data["petItems"] as? [String] ?? [])
        petOutfit = PetCatalog.outfit(from: data["petOutfit"])

        claimedAchievements = Set(data["achievements"] as? [String] ?? [])
        checkIns = FirestoreValue.int(data["checkIns"]) ?? 0
        let goals = data["dailyGoals"] as? [String: Any]
        dailyGoalsDay = FirestoreValue.int(goals?["day"])
        dailyGoalsDone = goals?["done"] as? [String] ?? []
        updateReminder()
    }

    private func applyHistory(_ records: [DailyDropRecord], isSaved: Bool) {
        var updated: [Int: DailyDropRecord] = [:]
        for record in records { updated[record.day] = record }
        if updated != history { history = updated }
        // If an admin resets a day in the console, playing it again counts as a new result.
        if let day = latestScoredDay, updated[day] == nil { latestScoredDay = nil }
        // Never keep an answer key for a day that can still be played or retried.
        for day in Array(revealedKeys.keys) {
            guard let record = updated[day], record.revealed || record.source == nil else {
                revealedKeys[day] = nil
                continue
            }
        }
        if isSaved { resumePendingWork() }
    }

    /// Finishes anything interrupted earlier, for example if the app closed between
    /// locking the answers and scoring them, and reveals answers for today's result.
    private func resumePendingWork() {
        guard isReady else { return }

        let pending = history.values
            .filter { (!$0.scored || $0.isRetryPending) && $0.day >= today - 1 }
            .map(\.day)
            .sorted()
        if !pending.isEmpty, scoringDays.isEmpty {
            let token = session
            Task {
                for day in pending {
                    do {
                        if history[day]?.scored == true {
                            try await scoreRetry(day: day)
                        } else {
                            try await score(day: day)
                        }
                    } catch {
                        guard session == token, !(error is CancellationError) else { return }
                        issue = error.localizedDescription
                        return
                    }
                }
            }
        }

        // Records from older versions have no source, and their key opens without "Show answers".
        if let record = history[today], record.scored, record.revealed || record.source == nil,
           revealedKeys[today] == nil {
            requestKey(day: today)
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
        let snapshot = try await keyDocument(day: day, source: history[day]?.source).getDocument(source: .server)
        guard let key = snapshot.data()?["answers"] as? [String],
              key.count == GamificationRules.questionsPerDrop else {
            throw DropStoreError.answerKeyUnavailable
        }
        return key
    }

    /// Asks the server whether the player's own locked answers are right. The rules allow
    /// each read only for a right answer, so "permission denied" means "wrong" and the
    /// correct option is not given away. The score itself is checked again by the rules.
    private func checkAnswers(day: Int, questions: [Int]) async throws -> [Bool] {
        let checks = database.collection("dailyDropChecks").document(GamificationRules.documentID(forDay: day))
            .collection("questions")
        var results: [Bool] = []
        for question in questions {
            do {
                _ = try await checks.document(String(question)).getDocument(source: .server)
                results.append(true)
            } catch {
                guard Self.isPermissionDenied(error) else { throw error }
                results.append(false)
            }
        }
        return results
    }

    private static func isPermissionDenied(_ error: Error) -> Bool {
        let nsError = error as NSError
        return nsError.domain == FirestoreErrorDomain
            && nsError.code == FirestoreErrorCode.Code.permissionDenied.rawValue
    }

    // MARK: F7 - Daily Drop

    /// Step 1 locks the answers on the server (one document per Spawne day, create-only).
    /// Step 2 asks the server which answers were right, which works only after step 1, and
    /// scores the day in a single transaction that the security rules re-check.
    func submitDailyDrop(answers: [String], forDay day: Int, doublePoints: Bool = false) async throws {
        refreshDay()
        guard isReady else { throw DropStoreError.notReady }
        guard day == today else { throw DropStoreError.dayChanged }
        guard !hasPlayedToday, !isSubmitting else { throw DropStoreError.alreadyPlayed }
        guard GamificationRules.canPlay(lastDropDay: lastDropDay, today: today) else {
            throw DropStoreError.dateUnavailable
        }
        guard GamificationRules.isValidAnswerSet(answers) else { throw DropStoreError.invalidAnswer }
        guard let source = questionSource else { throw DropStoreError.notReady }
        guard !doublePoints || held(.doublePoints) > 0 else { throw DropStoreError.powerUpUnavailable }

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
            let batch = database.batch()
            batch.setData([
                "day": day,
                "answers": answers,
                "createdAt": FieldValue.serverTimestamp(),
                "scored": false,
                "source": source.rawValue,
                "doublePoints": doublePoints
            ], forDocument: claim)
            if doublePoints { spend(.doublePoints, from: user, in: batch) }
            try await batch.commit()
        } catch {
            guard session == token else { throw CancellationError() }
            if (try? await claim.getDocument(source: .server).exists) == true {
                throw DropStoreError.alreadyPlayed
            }
            if session == token, questionSource != source { throw DropStoreError.questionsChanged }
            if Self.isPermissionDenied(error) { throw DropStoreError.clockMismatch }
            throw error
        }

        guard session == token else { throw CancellationError() }
        if history[day] == nil {
            history[day] = DailyDropRecord(day: day, answers: answers, source: source, doublePoints: doublePoints)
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
        let correct = try await checkAnswers(day: day, questions: Array(0..<GamificationRules.questionsPerDrop))
        guard session == token else { throw CancellationError() }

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
                let doublePoints = claimData["doublePoints"] as? Bool ?? false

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
                let score = GamificationRules.score(correctCount: correctCount, multiplier: multiplier,
                                                    doublePoints: doublePoints)
                let isPerfect = correctCount == GamificationRules.questionsPerDrop

                let points = (FirestoreValue.int(data["points"]) ?? 0) + score
                let best = max(FirestoreValue.int(data["bestStreakCount"]) ?? 0, outcome.streak)
                let played = (FirestoreValue.int(data["dropsPlayed"]) ?? 0) + 1
                let perfect = (FirestoreValue.int(data["perfectDrops"]) ?? 0) + (isPerfect ? 1 : 0)
                let totalCorrect = (FirestoreValue.int(data["totalCorrect"]) ?? 0) + correctCount

                // A new streak starts, so remember the pet of the one that ended.
                let endedDays = FirestoreValue.int(data["streakCount"]) ?? 0
                if outcome.streak == 1, let lastDay, endedDays >= PastPet.minimumDays {
                    let pet = user.collection("pastPets").document(GamificationRules.documentID(forDay: lastDay))
                    if try !transaction.getDocument(pet).exists {
                        transaction.setData([
                            "endedDay": lastDay,
                            "days": endedDays,
                            "outfit": data["petOutfit"] as? [String: Any] ?? [:],
                            "savedAt": FieldValue.serverTimestamp()
                        ], forDocument: pet)
                    }
                }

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
                    "totalCorrect": totalCorrect,
                    "source": claimData["source"] as? String ?? "",
                    "doublePoints": doublePoints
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
              let totalCorrect = values["totalCorrect"] as? Int,
              let source = values["source"] as? String,
              let doublePoints = values["doublePoints"] as? Bool else {
            throw DropStoreError.transactionFailed
        }

        history[day] = DailyDropRecord(
            day: day, answers: answers, scored: true, correct: correct, correctCount: correctCount,
            score: score, streak: streak, multiplier: multiplier, shieldUsed: shieldUsed,
            source: DailyDropRecord.Source(rawValue: source), doublePoints: doublePoints
        )
        self.points = points
        recordedStreak = streak
        bestStreakCount = best
        lastDropDay = day
        streakShields = shields
        dropsPlayed = played
        perfectDrops = perfect
        self.totalCorrect = totalCorrect
        updateReminder()
        if day == today { latestScoredDay = day }
    }

    // MARK: F8 - Using power-ups

    /// Takes one power-up in the same batch as its effect. The rules reject the whole batch
    /// if the player has none left.
    private func spend(_ powerUp: PowerUp, from user: DocumentReference, in batch: WriteBatch) {
        batch.updateData([
            "powerUps.\(powerUp.rawValue)": FieldValue.increment(Int64(-1)),
            "updatedAt": FieldValue.serverTimestamp()
        ], forDocument: user)
    }

    /// Runs one power-up at a time, so a double tap cannot spend two.
    private func usePowerUp(_ powerUp: PowerUp, _ change: (DocumentReference, WriteBatch) -> Void) async throws {
        guard isReady else { throw DropStoreError.notReady }
        guard !isUsingPowerUp, held(powerUp) > 0 else { throw DropStoreError.powerUpUnavailable }
        let token = session
        isUsingPowerUp = true
        defer { if session == token { isUsingPowerUp = false } }

        let user = try await userDocument()
        guard session == token else { throw CancellationError() }
        let batch = database.batch()
        change(user, batch)
        spend(powerUp, from: user, in: batch)
        do {
            try await batch.commit()
        } catch {
            if Self.isPermissionDenied(error) { throw DropStoreError.powerUpUnavailable }
            throw error
        }
    }

    /// Removes two wrong options from one of today's questions, before the answers are locked.
    func useHint(on question: Int) async throws {
        guard canPlayToday, questionSource == .api, removedOptions[question] == nil else {
            throw DropStoreError.powerUpUnavailable
        }
        let token = session
        let day = today
        try await usePowerUp(.hint) { user, batch in
            batch.setData([
                "day": day,
                "questions": FieldValue.arrayUnion([question])
            ], forDocument: user.collection("dropHints").document(GamificationRules.documentID(forDay: day)), merge: true)
        }
        await loadHints(for: [question], day: day, session: token)
    }

    /// Answers one wrong question again. The new answer is locked first and then scored.
    func useSecondChance(question: Int, answer: String) async throws {
        let day = today
        guard let record = history[day], record.canRetry,
              record.correct.indices.contains(question), !record.correct[question],
              GamificationRules.answerLetters.contains(answer), record.answers[question] != answer else {
            throw DropStoreError.powerUpUnavailable
        }
        try await usePowerUp(.secondChance) { user, batch in
            batch.updateData([
                "retryQuestion": question,
                "retryAnswer": answer
            ], forDocument: claimDocument(user, day: day))
        }
        try await scoreRetry(day: day)
    }

    /// Finishes the day without a Second Chance and opens the answer key.
    func showAnswers() async throws {
        let day = today
        guard let record = history[day], record.canRetry else { return }
        let user = try await userDocument()
        try await claimDocument(user, day: day).updateData(["revealed": true])
    }

    private func scoreRetry(day: Int) async throws {
        guard !scoringDays.contains(day) else { return }
        let token = session
        scoringDays.insert(day)
        defer { if session == token { scoringDays.remove(day) } }

        let user = try await userDocument()
        let claim = claimDocument(user, day: day)
        let saved = try await claim.getDocument(source: .server).data() ?? [:]
        guard let question = FirestoreValue.int(saved["retryQuestion"]) else { throw DropStoreError.transactionFailed }
        let isCorrect = try await checkAnswers(day: day, questions: [question]).first ?? false
        guard session == token else { throw CancellationError() }

        _ = try await database.runTransaction { @Sendable transaction, errorPointer -> Any? in
            do {
                let data = try transaction.getDocument(user).data() ?? [:]
                let drop = try transaction.getDocument(claim).data() ?? [:]
                // Already finished, for example on another device.
                if drop["revealed"] as? Bool == true { return nil }
                guard var correct = drop["correct"] as? [Bool], correct.indices.contains(question),
                      let oldCount = FirestoreValue.int(drop["correctCount"]),
                      let oldScore = FirestoreValue.int(drop["score"]),
                      let multiplier = FirestoreValue.int(drop["multiplier"]) else {
                    throw DropStoreError.transactionFailed
                }
                guard isCorrect else {
                    transaction.updateData(["revealed": true, "retryCorrect": false], forDocument: claim)
                    return nil
                }

                correct[question] = true
                let count = oldCount + 1
                let score = GamificationRules.score(correctCount: count, multiplier: multiplier,
                                                    doublePoints: drop["doublePoints"] as? Bool ?? false)
                let isPerfect = count == GamificationRules.questionsPerDrop
                transaction.updateData([
                    "revealed": true,
                    "retryCorrect": true,
                    "correct": correct,
                    "correctCount": count,
                    "score": score
                ], forDocument: claim)
                transaction.updateData([
                    "points": (FirestoreValue.int(data["points"]) ?? 0) + score - oldScore,
                    "perfectDrops": (FirestoreValue.int(data["perfectDrops"]) ?? 0) + (isPerfect ? 1 : 0),
                    "totalCorrect": (FirestoreValue.int(data["totalCorrect"]) ?? 0) + 1,
                    "updatedAt": FieldValue.serverTimestamp()
                ], forDocument: user)
            } catch {
                errorPointer?.pointee = error as NSError
            }
            return nil
        }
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

    func purchasePowerUp(_ powerUp: PowerUp) async throws {
        try await purchase(cost: powerUp.cost) { data in
            let held = PowerUp.held(in: data)[powerUp] ?? 0
            guard held < PowerUp.limit else { throw DropStoreError.powerUpLimitReached }
            return ["powerUps.\(powerUp.rawValue)": held + 1]
        }
    }

    func purchasePetItem(_ item: PetAccessory) async throws {
        guard let item = PetCatalog.item(item.id) else { throw DropStoreError.invalidReward }
        try await purchase(cost: item.cost) { data in
            // The rules compare this list with the stored one, so keep its order.
            let owned = data["petItems"] as? [String] ?? []
            guard !owned.contains(item.id) else { throw DropStoreError.alreadyOwned }
            return ["petItems": owned + [item.id]]
        }
    }

    /// Pays an achievement's points once. The rules check the goal and the amount again.
    func claimAchievement(_ achievement: Achievement) async throws {
        guard isUnlocked(achievement) else { throw DropStoreError.goalNotReached }
        let id = achievement.id
        try await changePoints(by: achievement.reward) { data in
            let claimed = data["achievements"] as? [String] ?? []
            guard !claimed.contains(id) else { throw DropStoreError.alreadyClaimed }
            return ["achievements": claimed + [id]]
        }
    }

    /// Pays one of today's goals. The day is compared with the server's clock.
    func claimDailyGoal(_ goal: DailyGoal) async throws {
        refreshDay()
        guard isReached(goal) else { throw DropStoreError.goalNotReached }
        let day = today
        try await changePoints(by: goal.reward) { data in
            let saved = data["dailyGoals"] as? [String: Any] ?? [:]
            let done = FirestoreValue.int(saved["day"]) == day ? (saved["done"] as? [String] ?? []) : []
            guard !done.contains(goal.rawValue) else { throw DropStoreError.alreadyClaimed }

            let goals: [String: Any] = ["day": day, "done": done + [goal.rawValue]]
            var fields: [String: Any] = ["dailyGoals": goals]
            if goal == .login { fields["checkIns"] = (FirestoreValue.int(data["checkIns"]) ?? 0) + 1 }
            return fields
        }
    }
    /// Awards 20 SP once per Bahrain day for taking a healthy break.
        func claimWellnessBreakReward() async throws {
            refreshDay()
            let day = today

            try await changePoints(by: 20) { data in
                guard FirestoreValue.int(data["wellnessBreakDay"]) != day else {
                    throw DropStoreError.alreadyClaimed
                }

                return ["wellnessBreakDay": day]
            }
        }

    private func purchase(
        cost: Int,
        change: @escaping @Sendable ([String: Any]) throws -> [String: Any]
    ) async throws {
        try await changePoints(by: -cost, change: change)
    }

    /// Adds or takes points and applies `change` in one transaction, using the balance on the server.
    private func changePoints(
        by amount: Int,
        change: @escaping @Sendable ([String: Any]) throws -> [String: Any]
    ) async throws {
        guard isReady else { throw DropStoreError.notReady }
        guard !isUpdatingReward else { throw DropStoreError.rewardInProgress }

        let token = session
        isUpdatingReward = true
        defer { if session == token { isUpdatingReward = false } }
        let reference = try await userDocument()
        guard session == token else { throw CancellationError() }

        _ = try await database.runTransaction { @Sendable transaction, errorPointer -> Any? in
            do {
                let data = try transaction.getDocument(reference).data() ?? [:]
                var fields = try change(data)
                let balance = (FirestoreValue.int(data["points"]) ?? 0) + amount
                guard balance >= 0 else { throw DropStoreError.insufficientPoints }
                fields["points"] = balance
                fields["updatedAt"] = FieldValue.serverTimestamp()
                transaction.updateData(fields, forDocument: reference)
            } catch {
                errorPointer?.pointee = error as NSError
            }
            return nil
        }

        // Show the new balance before the button can be used again.
        if let snapshot = try? await reference.getDocument(source: .server), session == token {
            applyUser(snapshot.data() ?? [:])
        }
    }

    /// Puts an owned accessory on the pet, or takes it off if it is already worn.
    func togglePetItem(_ item: PetAccessory) async throws {
        guard isReady else { throw DropStoreError.notReady }
        guard !isUpdatingReward else { throw DropStoreError.rewardInProgress }
        guard petItems.contains(item.id) else { throw DropStoreError.notOwned }

        let token = session
        isUpdatingReward = true
        defer { if session == token { isUpdatingReward = false } }
        let reference = try await userDocument()
        guard session == token else { throw CancellationError() }

        var outfit = petOutfit
        outfit[item.slot] = outfit[item.slot] == item.id ? nil : item.id
        try await reference.updateData([
            "petOutfit": PetCatalog.savedValue(outfit),
            "updatedAt": FieldValue.serverTimestamp()
        ])
        guard session == token else { return }
        petOutfit = outfit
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
