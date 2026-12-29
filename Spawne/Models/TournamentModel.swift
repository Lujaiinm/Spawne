import Foundation
import FirebaseFirestore

nonisolated struct TournamentModel: Identifiable, Sendable {
    let id: String
    let title: String
    let gameTitle: String
    let mode: String
    let scheduleText: String
    let scheduledAt: Date?
    let coverURL: String?
    let prizeOrXP: String
    let maxTeams: Int
    var registeredUserIds: [String]
    var status: String
    let bracketNotes: String
    let createdBy: String
    var bracketEntrants: [String]
    var bracketScores: [String: [Int]]

    init?(id: String, data: [String: Any]) {
        guard let title = data["title"] as? String, !title.isEmpty else { return nil }
        self.id = id
        self.title = title
        gameTitle = data["gameTitle"] as? String ?? ""
        mode = data["mode"] as? String ?? ""
        scheduleText = data["scheduleText"] as? String ?? ""
        scheduledAt = (data["scheduledAt"] as? Timestamp)?.dateValue()
        coverURL = data["coverURL"] as? String
        prizeOrXP = data["prizeOrXP"] as? String ?? ""
        maxTeams = data["maxTeams"] as? Int ?? (id == "gulf_clash" ? 160 : 32)
        registeredUserIds = data["registeredUserIds"] as? [String] ?? []
        status = data["status"] as? String ?? "Upcoming"
        bracketNotes = data["bracketNotes"] as? String ?? ""
        createdBy = data["createdBy"] as? String ?? ""
        bracketEntrants = data["bracketEntrants"] as? [String] ?? []
        bracketScores = data["bracketScores"] as? [String: [Int]] ?? [:]
    }

    static let scheduleTimeZone = TimeZone(secondsFromGMT: 3 * 3600) ?? .gmt

    static func scheduleLabel(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.timeZone = scheduleTimeZone
        return formatter.string(from: date) + " Bahrain time"
    }

    var scheduleLabel: String {
        scheduledAt.map(Self.scheduleLabel(for:)) ?? (scheduleText.isEmpty ? "Time to be announced" : scheduleText)
    }

    static func featured(in events: [Self], at now: Date = .now) -> Self? {
        let open = events.filter(\.acceptsRegistration)
        return open.first { ($0.scheduledAt ?? .distantPast) >= now }
            ?? open.first { $0.scheduledAt == nil }
    }

    var isCancelled: Bool { status.lowercased() == "cancelled" }

    var canDelete: Bool { registeredUserIds.isEmpty && bracketEntrants.isEmpty && bracketScores.isEmpty }

    var matches: [BracketMatch] { BracketMatch.build(entrants: bracketEntrants.count, scores: bracketScores) }

    var acceptsRegistration: Bool {
        bracketEntrants.isEmpty && ["upcoming", "open"].contains(status.lowercased())
    }
}

enum TournamentStatus: String {
    case open = "Open"
    case closed = "Closed"
    case cancelled = "Cancelled"
}

nonisolated struct BracketMatch: Identifiable, Sendable {
    let id: String
    let round: Int
    let left: Int?
    let right: Int?
    let scores: [Int]?
    let winner: Int?

    var readyForScore: Bool { left != nil && right != nil && scores == nil }

    static func build(entrants: Int, scores: [String: [Int]]) -> [BracketMatch] {
        guard (2...160).contains(entrants) else { return [] }
        var seeds = [1, 2]
        while seeds.count < entrants {
            let nextSize = seeds.count * 2
            seeds = seeds.flatMap { [$0, nextSize + 1 - $0] }
        }
        var slots = seeds.map { $0 <= entrants ? Optional($0) : nil }
        var matches: [BracketMatch] = []
        var round = 1
        while slots.count > 1 {
            var winners: [Int?] = []
            for slot in stride(from: 0, to: slots.count, by: 2) {
                let id = "\(round)-\(slot / 2)"
                let left = slots[slot]
                let right = slots[slot + 1]
                let pair = scores[id]
                let winner: Int?
                if let pair, pair.count == 2, pair[0] != pair[1], left != nil, right != nil {
                    winner = pair[0] > pair[1] ? left : right
                } else if round == 1 && (left == nil || right == nil) {
                    winner = left ?? right
                } else {
                    winner = nil
                }
                matches.append(BracketMatch(id: id, round: round, left: left, right: right, scores: pair, winner: winner))
                winners.append(winner)
            }
            slots = winners
            round += 1
        }
        return matches
    }
}
