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
        case .dallah, .bukhoor: return Color(red: 0.46, green: 0.78, blue: 0.94)
        case .cushion: return Color(red: 0.79, green: 0.60, blue: 0.96)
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
    static let background = Color(red: 0.09, green: 0.06, blue: 0.055)
    static let card = Color(red: 0.19, green: 0.12, blue: 0.10)
    static let gold = Color(red: 0.87, green: 0.70, blue: 0.41)
    static let cream = Color(red: 0.97, green: 0.89, blue: 0.77)
    static let muted = Color(red: 0.75, green: 0.65, blue: 0.55)
    static let burgundy = Color(red: 0.43, green: 0.13, blue: 0.15)
    static let green = Color(red: 0.55, green: 0.78, blue: 0.54)
}
