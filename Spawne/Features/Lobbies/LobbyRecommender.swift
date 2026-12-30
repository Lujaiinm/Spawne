import Foundation

nonisolated struct LobbyPick: Identifiable, Equatable, Sendable {
    let id: String
    let reason: String
}

/// Picks up to three open lobbies for a player, best match first.
nonisolated enum LobbyRecommender {
    nonisolated struct Candidate: Equatable, Sendable {
        let id: String
        let game: String
        let category: String
        let region: String
        let players: Int
        let capacity: Int
    }

    private nonisolated struct Match {
        let candidate: Candidate
        let score: Int
        let reason: String
    }

    static func picks(from lobbies: [Candidate], for preferences: PlayerPreferences,
                      limit: Int = 3) -> [LobbyPick] {
        let open = lobbies.filter { $0.players > 0 && $0.players < $0.capacity }
        let scored = open.map { match($0, preferences) }
        let relevant = scored.filter { $0.score > 0 }

        // If nothing matches, show any lobby with a free spot.
        return (relevant.isEmpty ? scored : relevant)
            .sorted { first, second in
                if first.score != second.score { return first.score > second.score }
                if first.candidate.players != second.candidate.players {
                    return first.candidate.players > second.candidate.players
                }
                return first.candidate.id < second.candidate.id
            }
            .prefix(limit)
            .map { LobbyPick(id: $0.candidate.id, reason: $0.reason) }
    }

    /// The game matters most, then the region, then casual or competitive.
    private static func match(_ lobby: Candidate, _ preferences: PlayerPreferences) -> Match {
        var score = 0
        var reasons: [String] = []

        if let game = preferences.games.first(where: { PopularGames.matches($0, lobby.game) }) {
            score += 4
            reasons.append("You play \(game)")
        }
        if !preferences.region.isEmpty,
           preferences.region.caseInsensitiveCompare(lobby.region) == .orderedSame {
            score += 2
            reasons.append("Your region")
        }
        if preferences.style != .both, preferences.style.rawValue == lobby.category {
            score += 1
            reasons.append(lobby.category)
        }
        return Match(candidate: lobby, score: score,
                     reason: reasons.isEmpty ? "Open now" : reasons.joined(separator: " · "))
    }
}
