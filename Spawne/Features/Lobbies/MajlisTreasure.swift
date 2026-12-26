import SwiftUI

// These rewards belong only to Feature 5. They do not use DropStore or SP.
enum MajlisTreasure: String, CaseIterable, Identifiable {
    case samboosa, dates, dallah, bukhoor, cushion, lantern
    var id: String { rawValue }

    var title: String {
        switch self {
        case .samboosa: return "Samboosa"
        case .dates: return "Dates platter"
        case .dallah: return "Dallah"
        case .bukhoor: return "Bukhoor burner"
        case .cushion: return "Sadu cushion"
        case .lantern: return "Golden lantern"
        }
    }
    var rarity: String {
        switch self {
        case .samboosa, .dates: return "Common"
        case .dallah, .bukhoor: return "Rare"
        case .cushion: return "Epic"
        case .lantern: return "Legendary"
        }
    }
    var requirement: String {
        switch self {
        case .samboosa: return "Join your first Majlis."
        case .dates: return "Join two different Majlis rooms."
        case .dallah: return "Send a message in Majlis chat."
        case .bukhoor: return "Visit all three Majlis rooms."
        case .cushion: return "Share samboosa or serve coffee in a room."
        case .lantern: return "Unlock the other five treasures."
        }
    }
    var symbol: String {
        switch self {
        case .samboosa: return "🥟"
        case .dates: return "🌴"
        case .dallah: return "🫖"
        case .bukhoor: return "🪔"
        case .cushion: return "🧶"
        case .lantern: return "🏮"
        }
    }
    var color: Color {
        switch self {
        case .samboosa, .dates: return MajlisPalette.cream
        case .dallah, .bukhoor: return PT.verified
        case .cushion: return PT.adaptive(Color(spawneHex: "C999F5"), light: Color(spawneHex: "7941A0"))
        case .lantern: return MajlisPalette.gold
        }
    }
    var hospitalityText: String? {
        switch self {
        case .samboosa: return "🥟 Shared samboosa with the Majlis!"
        case .dallah: return "☕ Served Arabic coffee to the Majlis!"
        default: return nil
        }
    }
    static func unlocked(from events: Set<String>) -> Set<MajlisTreasure> {
        let visits = MajlisDestination.allCases.filter { events.contains($0.rawValue) }.count
        var result: Set<MajlisTreasure> = []
        if visits >= 1 { result.insert(.samboosa) }
        if visits >= 2 { result.insert(.dates) }
        if events.contains("first-chat") { result.insert(.dallah) }
        if visits == 3 { result.insert(.bukhoor) }
        if events.contains("hospitality") { result.insert(.cushion) }
        if result.count == 5 { result.insert(.lantern) }
        return result
    }
}

enum MajlisPalette {
    static let artworkCream = Color(spawneHex: "F7E3C4")
    static var background: Color { PT.adaptive(Color(spawneHex: "170F0E"), light: Color(spawneHex: "F7EFE4")) }
    static var card: Color { PT.adaptive(Color(spawneHex: "301F1A"), light: Color(spawneHex: "FFFAF2")) }
    static var gold: Color { PT.adaptive(Color(spawneHex: "DEB369"), light: Color(spawneHex: "805116")) }
    static var cream: Color { PT.adaptive(artworkCream, light: Color(spawneHex: "382217")) }
    static var muted: Color { PT.adaptive(Color(spawneHex: "BFA68C"), light: Color(spawneHex: "695140")) }
    static let burgundy = Color(red: 0.43, green: 0.13, blue: 0.15)
    static var green: Color { PT.adaptive(Color(spawneHex: "8CC78A"), light: Color(spawneHex: "376737")) }
}
