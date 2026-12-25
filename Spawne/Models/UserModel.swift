import Foundation

struct UserProfileModel {
    var displayName = ""
    var gamertag = ""
    var bio = ""
    var location = ""
    var isPrivate = false
    var theme = ProfileTheme.obsidian
    var badges: [String] = []
    var showcaseBadges: [String] = []
    var avatarURL: String?
    var bannerURL: String?

    init() {}

    init(data: [String: Any]) {
        displayName = data["displayName"] as? String ?? data["username"] as? String ?? ""
        gamertag = data["gamertag"] as? String ?? ""
        bio = data["bio"] as? String ?? ""
        location = data["location"] as? String ?? ""
        isPrivate = data["isPrivate"] as? Bool ?? false
        theme = ProfileTheme(rawValue: data["theme"] as? String ?? "") ?? .obsidian
        badges = data["badges"] as? [String] ?? []
        showcaseBadges = (data["showcaseBadges"] as? [String] ?? []).filter { badges.contains($0) }
        avatarURL = data["avatarURL"] as? String
        bannerURL = data["bannerURL"] as? String
    }
}

enum ProfileTheme: String, CaseIterable, Identifiable {
    case obsidian = "Obsidian Neon"
    case violet = "Violet"
    case aqua = "Aqua"

    var id: String { rawValue }

    /// Shown in the picker. The raw value stays the same because it is saved in Firestore.
    /// "Obsidian Neon" uses the equipped reward theme's accent, so it is labelled that way
    /// to avoid confusion with the app-wide reward themes.
    var displayName: String {
        switch self {
        case .obsidian: return "Match my app theme"
        case .violet: return "Violet"
        case .aqua: return "Aqua"
        }
    }
}

