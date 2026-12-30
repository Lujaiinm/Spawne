import Foundation

/// The card other players can see, stored at `spawnePlayersPublic/{uid}`.
/// Status is kept in `playerPresence`, where the player chooses who sees it.
/// `activity` and `isPlaying` are only sent blank, to clear old values.
nonisolated struct PlayerCard: Equatable, Sendable {
    let name: String
    let handle: String
    let activity: String
    let isPlaying: Bool

    /// Builds the card a player should have from their private profile document.
    init(uid: String, profile: [String: Any]) {
        let identity = PlayerIdentity(uid: uid, fields: profile)
        name = identity.name
        handle = identity.handle
        activity = ""
        isPlaying = false
    }

    /// Reads the card that is live now.
    init(live data: [String: Any]) {
        name = data["name"] as? String ?? ""
        handle = data["handle"] as? String ?? ""
        activity = data["activity"] as? String ?? ""
        isPlaying = data["isPlaying"] as? Bool ?? false
    }

    var fields: [String: Any] {
        ["name": name, "handle": handle, "activity": activity, "isPlaying": isPlaying]
    }
}
