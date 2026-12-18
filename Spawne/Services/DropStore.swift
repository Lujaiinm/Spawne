import Combine
import Foundation
import SwiftUI
import FirebaseAuth
import FirebaseFirestore

// MARK: - Reward themes

/// A cosmetic theme that can be purchased, owned, and equipped by a player.
/// Firestore stores only the theme ID; the visual palette stays in this catalog.
struct RewardTheme: Identifiable, Equatable {
    let id: String
    let name: String
    let cost: Int
    let backgroundHex: String
    let cardHex: String
    let accentHex: String
    let glowHex: String
    let secondaryAccentHex: String

    var backgroundColor: Color { Color(spawneHex: backgroundHex) }
    var cardColor: Color { Color(spawneHex: cardHex) }
    var accentColor: Color { Color(spawneHex: accentHex) }
    var glowColor: Color { Color(spawneHex: glowHex) }
    var secondaryAccentColor: Color { Color(spawneHex: secondaryAccentHex) }
    var previewColors: [Color] { [accentColor, glowColor, secondaryAccentColor] }
}

enum RewardCatalog {
    static let defaultThemeID = "neon_fade"

    static let all: [RewardTheme] = [
        RewardTheme(
            id: "neon_fade",
            name: "Neon Fade",
            cost: 0,
            backgroundHex: "0E0E14",
            cardHex: "1A1C28",
            accentHex: "6C2BD9",
            glowHex: "6C2BD9",
            secondaryAccentHex: "00F5D4"
        ),
        RewardTheme(
            id: "aqua_pulse",
            name: "Aqua Pulse",
            cost: 3200,
            backgroundHex: "07171D",
            cardHex: "102832",
            accentHex: "35C9E8",
            glowHex: "1E789A",
            secondaryAccentHex: "A3F1FF"
        ),
        RewardTheme(
            id: "rose_surge",
            name: "Rose Surge",
            cost: 4500,
            backgroundHex: "1B0B16",
            cardHex: "2B1424",
            accentHex: "F04D88",
            glowHex: "A42C72",
            secondaryAccentHex: "FFB1C8"
        ),
        RewardTheme(
            id: "midnight_grid",
            name: "Midnight Grid",
            cost: 1200,
            backgroundHex: "080D1F",
            cardHex: "111B35",
            accentHex: "5878FF",
            glowHex: "2E45A0",
            secondaryAccentHex: "9BB0FF"
        ),
        RewardTheme(
            id: "solar_flare",
            name: "Solar Flare",
            cost: 900,
            backgroundHex: "1B1007",
            cardHex: "2B1B0B",
            accentHex: "FF9A2F",
            glowHex: "C85D22",
            secondaryAccentHex: "FFE09A"
        )
    ]

    static func theme(for id: String) -> RewardTheme {
        all.first(where: { $0.id == id }) ?? all[0]
    }
}

extension Color {
    /// Creates a SwiftUI color from a six-character RGB hex string.
    init(spawneHex: String) {
        let cleaned = spawneHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        let value = UInt64(cleaned, radix: 16) ?? 0
        let red = Double((value >> 16) & 0xFF) / 255
        let green = Double((value >> 8) & 0xFF) / 255
        let blue = Double(value & 0xFF) / 255
        self.init(red: red, green: green, blue: blue)
    }
}

// MARK: - Store errors

nonisolated enum DropStoreError: LocalizedError {
    case notReady
    case alreadyPlayed
    case insufficientPoints
    case alreadyOwned
    case notOwned
    case invalidReward
    case transactionFailed

    var errorDescription: String? {
        switch self {
        case .notReady:
            return "Your Spawne account is still loading. Please try again in a moment."
        case .alreadyPlayed:
            return "You have already completed today's Daily Drop. Come back tomorrow."
        case .insufficientPoints:
            return "You do not have enough Spawne Points for this reward."
        case .alreadyOwned:
            return "You already own this reward."
        case .notOwned:
            return "You need to unlock this reward before equipping it."
        case .invalidReward:
            return "This reward is not available. Please refresh and try again."
        case .transactionFailed:
            return "The update could not be confirmed. Please try again."
        }
    }
}

// MARK: - Daily Drop and rewards store

/// Shared state for F7 (Daily Drop and streaks) and F8 (points and cosmetic rewards).
/// All balance-changing operations use Firestore transactions to prevent duplicate claims
/// and spending more points than the player owns.
@MainActor
final class DropStore: ObservableObject {
    static let shared = DropStore()

    private let database = Firestore.firestore()
    private var listener: ListenerRegistration?
    private var hasStarted = false
    private var session = UUID()

    @Published private(set) var streakCount = 0
    @Published private(set) var bestStreakCount = 0
    @Published private(set) var lastStreakDate: String?
    @Published private(set) var points = 0
    @Published private(set) var claimedRewards: Set<String> = [RewardCatalog.defaultThemeID]
    @Published private(set) var equippedThemeID = RewardCatalog.defaultThemeID

    @Published private(set) var dailyDropLastPlayedDate: String?
    @Published private(set) var dailyDropSelectedAnswer: Int?
    @Published private(set) var dailyDropWasCorrect: Bool?

    @Published private(set) var isLoading = false
    @Published private(set) var isReady = false
    @Published private(set) var isSubmitting = false
    @Published var issue: String?

    private init() {}

    var theme: RewardTheme {
        RewardCatalog.theme(for: equippedThemeID)
    }

    /// The first color is used by the app's tab bar tint.
    var palette: [Color] {
        [theme.accentColor, theme.secondaryAccentColor]
    }

    var hasPlayedToday: Bool {
        dailyDropLastPlayedDate == Self.dayKey(for: Date())
    }

    // MARK: Startup and listening

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        let token = session
        Task { await connectToFirestore(session: token) }
    }

    func endAccountSession() {
        session = UUID()
        listener?.remove()
        listener = nil
        hasStarted = false
        isLoading = false
        isReady = false
        isSubmitting = false
        issue = nil
        apply([:])
    }

    func retry() {
        endAccountSession()
        start()
    }

    /// Re-evaluates the local-day state when the app becomes active.
    func refreshDay() {
        guard !hasPlayedToday else { return }
        dailyDropSelectedAnswer = nil
        dailyDropWasCorrect = nil
    }

    private func connectToFirestore(session token: UUID) async {
        guard session == token else { return }
        isLoading = true
        defer { if session == token { isLoading = false } }

        do {
            let userReference = try await userDocument()
            let snapshot = try await userReference.getDocument()
            guard session == token, AuthService.shared.currentUserId == userReference.documentID else { return }
            apply(snapshot.data() ?? [:])

            listener?.remove()
            listener = userReference.addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor in
                    guard let self, self.session == token,
                          AuthService.shared.currentUserId == userReference.documentID else { return }

                    if let error {
                        self.issue = "Could not sync your Spawne progress: \(error.localizedDescription)"
                        return
                    }

                    guard let snapshot else { return }
                    self.apply(snapshot.data() ?? [:])
                    self.isReady = true
                }
            }

            isReady = true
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

    private func apply(_ data: [String: Any]) {
        streakCount = data["streakCount"] as? Int ?? 0
        bestStreakCount = data["bestStreakCount"] as? Int ?? streakCount
        lastStreakDate = data["lastStreakDate"] as? String
        points = data["points"] as? Int ?? 0

        let owned = data["claimedRewards"] as? [String] ?? [RewardCatalog.defaultThemeID]
        claimedRewards = Set(owned)
        claimedRewards.insert(RewardCatalog.defaultThemeID)

        let cosmetics = data["equippedCosmetics"] as? [String: Any]
        let savedThemeID = cosmetics?["theme"] as? String ?? RewardCatalog.defaultThemeID
        equippedThemeID = RewardCatalog.all.contains(where: { $0.id == savedThemeID })
            ? savedThemeID
            : RewardCatalog.defaultThemeID

        dailyDropLastPlayedDate = data["dailyDropLastPlayedDate"] as? String
        let savedAnswer = data["dailyDropSelectedAnswer"] as? Int
        dailyDropSelectedAnswer = savedAnswer == -1 ? nil : savedAnswer
        dailyDropWasCorrect = data["dailyDropWasCorrect"] as? Bool

        if !hasPlayedToday {
            dailyDropSelectedAnswer = nil
            dailyDropWasCorrect = nil
        }
    }

    // MARK: F7 - Daily Drop and streaks

    /// Submits one answer per local calendar day. Any submitted answer maintains the streak;
    /// a correct answer also awards 50 SP. A missed calendar day resets the current streak to 1.
    func submitDailyAnswer(selectedAnswer: Int, correctAnswer: Int) async throws {
        guard isReady else { throw DropStoreError.notReady }
        guard !hasPlayedToday, !isSubmitting else { throw DropStoreError.alreadyPlayed }

        let token = session
        isSubmitting = true
        defer { if session == token { isSubmitting = false } }

        let reference = try await userDocument()
        guard session == token else { throw CancellationError() }
        let now = Date()
        let today = Self.dayKey(for: now)
        let yesterdayDate = Calendar.current.date(byAdding: .day, value: -1, to: now) ?? now
        let yesterday = Self.dayKey(for: yesterdayDate)
        let isCorrect = selectedAnswer == correctAnswer

        let result = try await database.runTransaction { @Sendable transaction, errorPointer -> Any? in
            do {
                let snapshot = try transaction.getDocument(reference)
                let data = snapshot.data() ?? [:]

                if (data["dailyDropLastPlayedDate"] as? String) == today {
                    errorPointer?.pointee = DropStoreError.alreadyPlayed as NSError
                    return nil
                }

                let previousStreakDate = data["lastStreakDate"] as? String
                let currentStreak = data["streakCount"] as? Int ?? 0

                let nextStreak = GamificationRules.nextStreakCount(
                    currentStreak: currentStreak,
                    lastStreakDate: previousStreakDate,
                    today: today,
                    yesterday: yesterday
                )

                let bestStreak = max(data["bestStreakCount"] as? Int ?? 0, nextStreak)
                let currentPoints = data["points"] as? Int ?? 0
                let nextPoints = GamificationRules.pointsAfterDailyDrop(
                    currentPoints: currentPoints,
                    answerWasCorrect: isCorrect
                )

                transaction.setData([
                    "streakCount": nextStreak,
                    "bestStreakCount": bestStreak,
                    "lastStreakDate": today,
                    "dailyDropLastPlayedDate": today,
                    "dailyDropSelectedAnswer": selectedAnswer,
                    "dailyDropWasCorrect": isCorrect,
                    "points": nextPoints,
                    "updatedAt": FieldValue.serverTimestamp()
                ], forDocument: reference, merge: true)

                return [
                    "streakCount": nextStreak,
                    "bestStreakCount": bestStreak,
                    "points": nextPoints
                ] as [String: Any]
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }

        guard session == token, AuthService.shared.currentUserId == reference.documentID else { return }
        guard let updatedValues = result as? [String: Any],
              let updatedStreak = updatedValues["streakCount"] as? Int,
              let updatedBestStreak = updatedValues["bestStreakCount"] as? Int,
              let updatedPoints = updatedValues["points"] as? Int else {
            throw DropStoreError.transactionFailed
        }

        streakCount = updatedStreak
        bestStreakCount = updatedBestStreak
        points = updatedPoints
        lastStreakDate = today
        dailyDropLastPlayedDate = today
        dailyDropSelectedAnswer = selectedAnswer
        dailyDropWasCorrect = isCorrect
    }

    // MARK: F8 - Purchase and equip rewards

    func purchaseReward(_ reward: RewardTheme) async throws {
        guard isReady else { throw DropStoreError.notReady }
        guard let catalogReward = RewardCatalog.all.first(where: { $0.id == reward.id }) else {
            throw DropStoreError.invalidReward
        }

        let token = session
        let reference = try await userDocument()
        guard session == token else { throw CancellationError() }
        let rewardID = catalogReward.id
        let rewardCost = catalogReward.cost
        let result = try await database.runTransaction { @Sendable transaction, errorPointer -> Any? in
            do {
                let snapshot = try transaction.getDocument(reference)
                let data = snapshot.data() ?? [:]
                var owned = data["claimedRewards"] as? [String] ?? [RewardCatalog.defaultThemeID]

                if owned.contains(rewardID) {
                    errorPointer?.pointee = DropStoreError.alreadyOwned as NSError
                    return nil
                }

                let currentPoints = data["points"] as? Int ?? 0
                guard let remainingPoints = GamificationRules.balanceAfterPurchase(
                    currentPoints: currentPoints,
                    rewardCost: rewardCost
                ) else {
                    errorPointer?.pointee = DropStoreError.insufficientPoints as NSError
                    return nil
                }

                owned.append(rewardID)

                transaction.setData([
                    "points": remainingPoints,
                    "claimedRewards": owned,
                    "updatedAt": FieldValue.serverTimestamp()
                ], forDocument: reference, merge: true)

                return [
                    "points": remainingPoints,
                    "claimedRewards": owned
                ] as [String: Any]
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }

        guard session == token, AuthService.shared.currentUserId == reference.documentID else { return }
        guard let updatedValues = result as? [String: Any],
              let updatedPoints = updatedValues["points"] as? Int,
              let owned = updatedValues["claimedRewards"] as? [String] else {
            throw DropStoreError.transactionFailed
        }

        points = updatedPoints
        claimedRewards = Set(owned)
        claimedRewards.insert(RewardCatalog.defaultThemeID)
    }

    func equipReward(_ reward: RewardTheme) async throws {
        guard isReady else { throw DropStoreError.notReady }
        guard claimedRewards.contains(reward.id) else { throw DropStoreError.notOwned }
        guard RewardCatalog.all.contains(where: { $0.id == reward.id }) else {
            throw DropStoreError.invalidReward
        }

        let token = session
        let reference = try await userDocument()
        guard session == token else { throw CancellationError() }
        try await reference.setData([
            "equippedCosmetics": ["theme": reward.id],
            "updatedAt": FieldValue.serverTimestamp()
        ], merge: true)

        // Update immediately; the Firestore listener also confirms this value.
        guard session == token, AuthService.shared.currentUserId == reference.documentID else { return }
        equippedThemeID = reward.id
    }

    // MARK: Date helpers

    private static func dayKey(for date: Date) -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }
}
