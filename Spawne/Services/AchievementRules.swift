import Foundation

/// A long-term badge that pays Spawne Points once (Features 7 and 8).
/// Goals and rewards are checked again on the server (`spawneAchievements()` in the rules).
nonisolated struct Achievement: Identifiable, Equatable, Sendable {
    /// The saved number an achievement counts. The raw value is the Firestore field.
    nonisolated enum Stat: String, Sendable {
        case bestStreak = "bestStreakCount"
        case dropsPlayed
        case perfectDrops
        case totalCorrect
        case checkIns
        case themes = "claimedRewards"
        case petItems
        case petOutfit
    }

    let id: String
    let title: String
    let detail: String
    let icon: String
    let stat: Stat
    let goal: Int
    let reward: Int
}

nonisolated enum AchievementCatalog {
    static let all: [Achievement] = [
        // The best streak also covers players who played before drops were counted.
        Achievement(id: "first_pulse", title: "First Pulse", detail: "Complete your first Daily Drop.",
                    icon: "bolt.fill", stat: .bestStreak, goal: 1, reward: 50),
        Achievement(id: "it_hatched", title: "It Hatched!", detail: "Reach a 3-day streak and hatch your egg.",
                    icon: "pawprint.fill", stat: .bestStreak, goal: 3, reward: 75),
        Achievement(id: "on_a_roll", title: "On a Roll", detail: "Build a 7-day streak.",
                    icon: "flame.fill", stat: .bestStreak, goal: 7, reward: 150),
        Achievement(id: "twelve_day_legend", title: "12-Day Legend", detail: "Reach a 12-day streak.",
                    icon: "crown.fill", stat: .bestStreak, goal: 12, reward: 200),
        Achievement(id: "monthly_champion", title: "Monthly Champion", detail: "Reach a 30-day streak.",
                    icon: "medal.fill", stat: .bestStreak, goal: 30, reward: 500),
        Achievement(id: "living_legend", title: "Living Legend", detail: "Reach a 60-day streak, your pet's final form.",
                    icon: "trophy.fill", stat: .bestStreak, goal: 60, reward: 1000),
        Achievement(id: "regular", title: "Regular", detail: "Play 10 Daily Drops.",
                    icon: "gamecontroller.fill", stat: .dropsPlayed, goal: 10, reward: 100),
        Achievement(id: "dedicated", title: "Dedicated", detail: "Play 50 Daily Drops.",
                    icon: "calendar", stat: .dropsPlayed, goal: 50, reward: 400),
        Achievement(id: "perfect_drop", title: "Perfect Drop", detail: "Get all three answers right in one Drop.",
                    icon: "star.fill", stat: .perfectDrops, goal: 1, reward: 75),
        Achievement(id: "flawless_ten", title: "Flawless Ten", detail: "Finish 10 perfect Drops.",
                    icon: "sparkles", stat: .perfectDrops, goal: 10, reward: 300),
        Achievement(id: "sharp_shooter", title: "Sharp Shooter", detail: "Get 30 Daily Drop answers right.",
                    icon: "scope", stat: .totalCorrect, goal: 30, reward: 150),
        Achievement(id: "quiz_master", title: "Quiz Master", detail: "Get 100 Daily Drop answers right.",
                    icon: "lightbulb.fill", stat: .totalCorrect, goal: 100, reward: 400),
        Achievement(id: "familiar_face", title: "Familiar Face", detail: "Claim the daily login on 7 days.",
                    icon: "hand.wave.fill", stat: .checkIns, goal: 7, reward: 75),
        Achievement(id: "part_of_the_family", title: "Part of the Family", detail: "Claim the daily login on 30 days.",
                    icon: "house.fill", stat: .checkIns, goal: 30, reward: 250),
        Achievement(id: "dressed_up", title: "Dressed Up", detail: "Get your first pet accessory.",
                    icon: "bag.fill", stat: .petItems, goal: 1, reward: 50),
        Achievement(id: "full_look", title: "Full Look", detail: "Dress your pet's head, face and neck together.",
                    icon: "tshirt.fill", stat: .petOutfit, goal: 3, reward: 150),
        Achievement(id: "full_wardrobe", title: "Full Wardrobe", detail: "Own all nine pet accessories.",
                    icon: "shippingbox.fill", stat: .petItems, goal: 9, reward: 750),
        Achievement(id: "theme_collector", title: "Style Collector",
                    detail: "Buy three reward themes. The free Neon Fade theme does not count.",
                    icon: "paintpalette.fill", stat: .themes, goal: 3, reward: 300)
    ]
}

/// Small goals that start again every Spawne day (midnight, Bahrain time).
/// The raw value is saved on the server; rewards match `spawneDailyGoals()` in the rules.
nonisolated enum DailyGoal: String, CaseIterable, Identifiable, Sendable {
    case login
    case play
    case twoRight = "two_right"
    case allDone = "all_done"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .login: return "Log in today"
        case .play: return "Play the Daily Drop"
        case .twoRight: return "Get 2 answers right"
        case .allDone: return "Claim all three goals"
        }
    }

    var icon: String {
        switch self {
        case .login: return "hand.wave.fill"
        case .play: return "bolt.fill"
        case .twoRight: return "checkmark.seal.fill"
        case .allDone: return "gift.fill"
        }
    }

    var reward: Int {
        switch self {
        case .login: return 10
        case .play: return 15
        case .twoRight: return 25
        case .allDone: return 30
        }
    }
}
