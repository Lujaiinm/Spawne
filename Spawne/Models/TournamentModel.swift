import Foundation

struct TournamentModel: Identifiable {
    let id: String
    let title: String
    let gameTitle: String
    let mode: String
    let scheduleText: String
    let prizeOrXP: String
    let maxTeams: Int
    var registeredUserIds: [String]
    var status: String
    let bracketNotes: String

    init?(id: String, data: [String: Any]) {
        guard let title = data["title"] as? String, !title.isEmpty else { return nil }
        self.id = id
        self.title = title
        gameTitle = data["gameTitle"] as? String ?? ""
        mode = data["mode"] as? String ?? ""
        scheduleText = data["scheduleText"] as? String ?? ""
        prizeOrXP = data["prizeOrXP"] as? String ?? ""
        maxTeams = data["maxTeams"] as? Int ?? (id == "gulf_clash" ? 160 : 32)
        registeredUserIds = data["registeredUserIds"] as? [String] ?? []
        status = data["status"] as? String ?? "Upcoming"
        bracketNotes = data["bracketNotes"] as? String ?? ""
    }

    var acceptsRegistration: Bool {
        ["upcoming", "open"].contains(status.lowercased())
    }
}

enum TournamentStatus: String {
    case open = "Open"
    case closed = "Closed"
}
