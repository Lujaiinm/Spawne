import Foundation

/// Popular games to pick from, and a way to match names people type by hand.
nonisolated enum PopularGames {
    static let games = ["Valorant", "Fortnite", "Overwatch 2", "Rocket League", "EA Sports FC",
                        "Call of Duty", "Minecraft", "Roblox", "League of Legends", "PUBG Mobile"]

    /// Lobby names are typed freely, so "OW2", "overwatch" and "Overwatch 2" must count as one game.
    private static let nicknames = [
        "val": "valorant", "valo": "valorant",
        "fn": "fortnite",
        "ow": "overwatch2", "overwatch": "overwatch2",
        "rl": "rocketleague",
        "fc": "easportsfc", "eafc": "easportsfc", "fifa": "easportsfc",
        "cod": "callofduty", "warzone": "callofduty", "codwarzone": "callofduty",
        "mc": "minecraft",
        "lol": "leagueoflegends", "league": "leagueoflegends",
        "pubg": "pubgmobile"
    ]

    static func key(for game: String) -> String {
        let folded = game.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let plain = folded.filter { $0.isLetter || $0.isNumber }
        if let known = nicknames[plain] { return known }

        // "EA FC 26" and "OW2" carry a number that changes between releases.
        var unnumbered = plain
        while unnumbered.last?.isNumber == true { unnumbered.removeLast() }
        if let known = nicknames[unnumbered] { return known }

        // "Valorant ranked" is still Valorant.
        return games.map(plainKey).first { plain.hasPrefix($0) } ?? plain
    }

    static func matches(_ first: String, _ second: String) -> Bool {
        let firstKey = key(for: first)
        return !firstKey.isEmpty && firstKey == key(for: second)
    }

    /// Adds a typed game. "ow2" ticks Overwatch 2 instead of adding a second copy of it.
    static func adding(_ typed: String, to picked: [String]) -> [String] {
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return picked }
        let game = (games + picked).first { matches($0, name) } ?? String(name.prefix(40))
        return picked.contains(game) ? picked : picked + [game]
    }

    private static func plainKey(_ game: String) -> String {
        game.lowercased().filter { $0.isLetter || $0.isNumber }
    }
}
