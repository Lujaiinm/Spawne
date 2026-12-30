import Foundation

/// Rewards that are used up (Feature 8). Prices and the limit are checked again on the
/// server (`validPowerUpPurchase()` in the rules).
nonisolated enum PowerUp: String, CaseIterable, Identifiable, Sendable {
    case hint
    case secondChance
    case doublePoints

    /// The most of each power-up a player can hold.
    static let limit = 5

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hint: return "Hint"
        case .secondChance: return "Second Chance"
        case .doublePoints: return "Double Points"
        }
    }

    var detail: String {
        switch self {
        case .hint: return "Removes two wrong options from one Daily Drop question."
        case .secondChance: return "Answer one wrong question again after your Drop is scored."
        case .doublePoints: return "Doubles everything you earn from one Daily Drop."
        }
    }

    var icon: String {
        switch self {
        case .hint: return "lightbulb.fill"
        case .secondChance: return "arrow.counterclockwise"
        case .doublePoints: return "multiply.circle.fill"
        }
    }

    var cost: Int {
        switch self {
        case .hint: return 50
        case .secondChance: return 100
        case .doublePoints: return 200
        }
    }

    static func held(in data: [String: Any]) -> [PowerUp: Int] {
        let saved = data["powerUps"] as? [String: Any] ?? [:]
        var held: [PowerUp: Int] = [:]
        for powerUp in allCases {
            held[powerUp] = max(FirestoreValue.int(saved[powerUp.rawValue]) ?? 0, 0)
        }
        return held
    }
}
