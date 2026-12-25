import SwiftUI

// MARK: - Reward themes

/// A cosmetic theme that can be purchased, owned, and equipped by a player.
/// Firestore stores only the theme ID; the palette stays in this catalog.
/// Prices are checked again on the server (`spawneRewardPrices()` in the rules).
struct RewardTheme: Identifiable, Equatable {
    let id: String
    let name: String
    let tagline: String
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
    var isFree: Bool { cost == 0 }
}

enum RewardCatalog {
    static let defaultThemeID = "neon_fade"

    static let all: [RewardTheme] = [
        RewardTheme(
            id: "neon_fade",
            name: "Neon Fade",
            tagline: "The original Spawne look.",
            cost: 0,
            backgroundHex: "0E0E14",
            cardHex: "1A1C28",
            accentHex: "6C2BD9",
            glowHex: "6C2BD9",
            secondaryAccentHex: "00F5D4"
        ),
        RewardTheme(
            id: "solar_flare",
            name: "Solar Flare",
            tagline: "Warm amber for late-night sessions.",
            cost: 900,
            backgroundHex: "1B1007",
            cardHex: "2B1B0B",
            accentHex: "FF9A2F",
            glowHex: "C85D22",
            secondaryAccentHex: "FFE09A"
        ),
        RewardTheme(
            id: "midnight_grid",
            name: "Midnight Grid",
            tagline: "Deep blue with an electric edge.",
            cost: 1200,
            backgroundHex: "080D1F",
            cardHex: "111B35",
            accentHex: "5878FF",
            glowHex: "2E45A0",
            secondaryAccentHex: "9BB0FF"
        ),
        RewardTheme(
            id: "pearl_diver",
            name: "Pearl Diver",
            tagline: "Sand and pearl, inspired by Bahrain's pearling heritage.",
            cost: 2400,
            backgroundHex: "14110E",
            cardHex: "241E18",
            accentHex: "C99A55",
            glowHex: "8A6A3C",
            secondaryAccentHex: "F4EEE2"
        ),
        RewardTheme(
            id: "aqua_pulse",
            name: "Aqua Pulse",
            tagline: "Cool cyan, calm under pressure.",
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
            tagline: "Bold pink for main-character energy.",
            cost: 4500,
            backgroundHex: "1B0B16",
            cardHex: "2B1424",
            accentHex: "F04D88",
            glowHex: "A42C72",
            secondaryAccentHex: "FFB1C8"
        )
    ]

    static var defaultTheme: RewardTheme { all[0] }

    static func theme(for id: String) -> RewardTheme {
        all.first(where: { $0.id == id }) ?? defaultTheme
    }

    static func isKnown(_ id: String) -> Bool {
        all.contains(where: { $0.id == id })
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
