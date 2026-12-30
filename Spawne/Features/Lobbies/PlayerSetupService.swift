import FirebaseFirestore
import Foundation

/// Saves what a new player chooses, and their preferences when they change them later.
@MainActor
struct PlayerSetupService {
    private var users: CollectionReference { Firestore.firestore().collection("users") }

    func finish(uid: String, name: String, gamertag: String?, removesGamertag: Bool,
                preferences: PlayerPreferences, shareCard: Bool) async throws {
        var fields: [String: Any] = [
            "displayName": name,
            "preferences": preferences.fields,
            "onboardedAt": FieldValue.serverTimestamp()
        ]
        fields.merge(gamertagFields(gamertag, removes: removesGamertag)) { _, new in new }
        let user = users.document(uid)
        try await user.setData(fields, merge: true)

        // The account is ready either way. If this fails, Discover still offers to share the card.
        guard shareCard, let profile = try? await user.getDocument().data(),
              profile["isPrivate"] as? Bool != true else { return }
        let card = PlayerCard(uid: uid, profile: profile)
        try? await Firestore.firestore().collection("spawnePlayersPublic").document(uid)
            .setData(card.fields, merge: true)
    }

    /// Keeps whatever was already filled in. Does not wait for the server, so skipping works straight away.
    func skip(uid: String, name: String, gamertag: String?, removesGamertag: Bool,
              preferences: PlayerPreferences) {
        var fields: [String: Any] = ["onboardedAt": FieldValue.serverTimestamp()]
        if !name.isEmpty { fields["displayName"] = name }
        fields.merge(gamertagFields(gamertag, removes: removesGamertag)) { _, new in new }
        if preferences.hasPicks { fields["preferences"] = preferences.fields }
        users.document(uid).setData(fields, merge: true)
    }

    /// The same two fields `ProfileAndTournamentService.saveGamertag` writes.
    private func gamertagFields(_ gamertag: String?, removes: Bool) -> [String: Any] {
        if removes { return ["gamertag": FieldValue.delete(), "username": FieldValue.delete()] }
        guard let gamertag else { return [:] }
        return ["gamertag": gamertag, "username": gamertag]
    }

    func save(_ preferences: PlayerPreferences, uid: String) async throws {
        try await users.document(uid).setData(["preferences": preferences.fields], merge: true)
    }
}
