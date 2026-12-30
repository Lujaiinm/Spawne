import Foundation

/// What a player told us they like. Saved in the `preferences` map on `users/{uid}`.
nonisolated struct PlayerPreferences: Equatable, Sendable {
    var games: [String] = []
    var style = PlayStyle.both
    var region = ""

    init() {}

    init(profile: [String: Any]) {
        let saved = profile["preferences"] as? [String: Any] ?? [:]
        games = (saved["games"] as? [String] ?? []).filter { !$0.isEmpty }
        style = PlayStyle(rawValue: saved["style"] as? String ?? "") ?? .both
        region = saved["region"] as? String ?? ""
    }

    var fields: [String: Any] {
        ["games": games, "style": style.rawValue, "region": region]
    }

    /// False until the player picks a game, a region or a mode.
    var hasPicks: Bool { !games.isEmpty || !region.isEmpty || style != .both }

    /// A new account has not finished setup and has no display name yet.
    /// Sign-up saves the gamertag as the username too, so a matching username does not count as a name.
    static func needsSetup(profile: [String: Any]) -> Bool {
        guard profile["onboardedAt"] == nil else { return false }
        func text(_ key: String) -> String {
            (profile[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let username = text("username")
        return text("displayName").isEmpty && (username.isEmpty || username == text("gamertag"))
    }
}
