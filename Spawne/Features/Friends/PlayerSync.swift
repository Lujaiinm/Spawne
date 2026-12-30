import FirebaseAuth
import FirebaseFirestore
import Foundation
import Observation

/// Copies the signed-in player's name from `users/{uid}` to their public card,
/// lobby seat, Majlis seat and chats. Also holds their game preferences.
/// ContentView holds `shared`, so it is running once the tabs open.
@MainActor
@Observable
final class PlayerSync {
    static let shared = PlayerSync()

    private(set) var preferences = PlayerPreferences()
    private(set) var isLoaded = false
    /// True for a new account that has no name yet and has not been through setup.
    private(set) var needsSetup = false

    /// What the server has confirmed about the profile. Unsent local edits are ignored.
    private nonisolated struct Profile: Equatable, Sendable {
        let card: PlayerCard
        let isPrivate: Bool
        let hasName: Bool
    }

    @ObservationIgnored private var authListener: AuthStateDidChangeListenerHandle?
    @ObservationIgnored private var uid: String?
    @ObservationIgnored private var session = UUID()
    @ObservationIgnored private var setupIsDone = false
    @ObservationIgnored private var listeners: [ListenerRegistration] = []
    @ObservationIgnored private var profile: Profile?
    @ObservationIgnored private var liveCard: PlayerCard?
    @ObservationIgnored private var lastCardSent: PlayerCard?
    @ObservationIgnored private var lastNameSent: String?
    @ObservationIgnored private var renameTask: Task<Void, Never>?

    private init() {
        authListener = Auth.auth().addStateDidChangeListener { [weak self] _, _ in
            Task { @MainActor in self?.followAccount() }
        }
    }

    /// Setup was finished or skipped. It is not offered again in this session, even if the save fails.
    func setupFinished() {
        setupIsDone = true
        needsSetup = false
    }

    private func followAccount() {
        let current = Auth.auth().currentUser?.uid
        guard uid != current else { return }
        stop()
        guard let id = current else { return }
        uid = id
        let token = session
        let database = Firestore.firestore()

        listeners.append(
            database.collection("users").document(id)
                .addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, _ in
                    guard let snapshot else { return }
                    let data = snapshot.data() ?? [:]
                    let preferences = PlayerPreferences(profile: data)
                    let name = data["displayName"] as? String ?? data["username"] as? String ?? ""
                    let profile = Profile(
                        card: PlayerCard(uid: id, profile: data),
                        isPrivate: data["isPrivate"] as? Bool ?? false,
                        hasName: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                    let confirmed = Self.isConfirmed(snapshot)
                    let isNew = confirmed && PlayerPreferences.needsSetup(profile: data)
                    // Offline on a new phone, "no profile" only means it has not been downloaded yet.
                    let isKnown = snapshot.exists || !snapshot.metadata.isFromCache
                    Task { @MainActor in
                        guard let self, self.session == token else { return }
                        let needsSetup = isNew && !self.setupIsDone
                        if self.needsSetup != needsSetup { self.needsSetup = needsSetup }
                        if self.preferences != preferences { self.preferences = preferences }
                        if isKnown, !self.isLoaded { self.isLoaded = true }
                        guard confirmed else { return }
                        if self.profile != profile {
                            self.profile = profile
                            self.updateCard()
                        }
                        self.updateCopies()
                    }
                }
        )

        listeners.append(
            database.collection("spawnePlayersPublic").document(id)
                .addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, _ in
                    guard let snapshot, Self.isConfirmed(snapshot) else { return }
                    let card = snapshot.data().map { PlayerCard(live: $0) }
                    Task { @MainActor in
                        guard let self, self.session == token else { return }
                        self.liveCard = card
                        self.updateCard()
                    }
                }
        )
    }

    private func stop() {
        session = UUID()
        listeners.forEach { $0.remove() }
        listeners = []
        renameTask?.cancel()
        renameTask = nil
        uid = nil
        profile = nil
        liveCard = nil
        lastCardSent = nil
        lastNameSent = nil
        preferences = PlayerPreferences()
        isLoaded = false
        needsSetup = false
        setupIsDone = false
    }

    private nonisolated static func isConfirmed(_ snapshot: DocumentSnapshot) -> Bool {
        !snapshot.metadata.isFromCache && !snapshot.metadata.hasPendingWrites
    }

    // MARK: Public card

    /// Only updates a card the player already chose to share, and never while they are private.
    private func updateCard() {
        guard let uid, let profile, !profile.isPrivate, let liveCard else { return }
        guard liveCard != profile.card else {
            lastCardSent = nil
            return
        }
        // If the server refuses a card, do not send the same one in a loop.
        guard lastCardSent != profile.card else { return }
        lastCardSent = profile.card
        Firestore.firestore().collection("spawnePlayersPublic").document(uid)
            .setData(profile.card.fields, merge: true)
    }

    // MARK: Lobby, Majlis and chat copies

    private func updateCopies() {
        guard let uid, let profile, profile.hasName, lastNameSent != profile.card.name else { return }
        let name = profile.card.name
        lastNameSent = name
        renameTask?.cancel()
        renameTask = Task {
            // A short wait, so two quick changes do not become two rounds of updates.
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let seatsDone = await renameSeats(to: name, uid: uid)
            guard !Task.isCancelled else { return }
            let chatsDone = await renameChats(to: name, uid: uid)
            guard !Task.isCancelled else { return }
            // Cleared so the next profile update tries again.
            if !seatsDone || !chatsDone { lastNameSent = nil }
        }
    }

    /// Returns false if it should be tried again. If the rules refused it, retrying won't help.
    private func renameSeats(to name: String, uid: String) async -> Bool {
        let database = Firestore.firestore()
        let slots = database.collection("users").document(uid).collection("spawneRoomSlots")
        var isDone = true

        for kind in ["party", "majlis"] {
            do {
                let slot = try await slots.document(kind).getDocument()
                guard let roomID = slot.data()?["roomId"] as? String,
                      !roomID.isEmpty, !roomID.contains("/") else { continue }
                let room = database.collection("lobbies").document(roomID)

                // A transaction, so leaving the room at the same moment cannot add the player back.
                _ = try await database.runTransaction { transaction, errorPointer in
                    do {
                        let members = try transaction.getDocument(room).data()?["members"] as? [String: [String: Any]]
                        guard let seat = members?[uid], seat["name"] as? String != name else { return nil }
                        transaction.updateData([FieldPath(["members", uid, "name"]): name], forDocument: room)
                    } catch {
                        errorPointer?.pointee = error as NSError
                    }
                    return nil
                }
            } catch {
                if !isRefused(error) { isDone = false }
            }
        }
        return isDone
    }

    private func renameChats(to name: String, uid: String) async -> Bool {
        let database = Firestore.firestore()
        let query = database.collection("chats").whereField("memberIds", arrayContains: uid)
        guard let chats = try? await query.getDocuments() else { return false }

        var waiting = chats.documents.filter { chat in
            let names = chat.data()["memberNames"] as? [String: String]
            guard let current = names?[uid] else { return false }
            return current != name
        }.map(\.reference)

        while !waiting.isEmpty {
            guard !Task.isCancelled else { return true }
            // An open chat keeps sending under the name it was opened with, and the rules only accept
            // the name stored in the chat. Changing it now would block sending, so wait until it closes.
            guard let next = waiting.firstIndex(where: { $0.documentID != InboxStore.shared.activeChatId }) else {
                try? await Task.sleep(for: .seconds(1))
                continue
            }
            let chat = waiting.remove(at: next)
            do {
                // A transaction, so the name only changes here once the server accepts it.
                // Otherwise a refused update could block sending in that chat for a moment.
                _ = try await database.runTransaction { transaction, _ in
                    transaction.updateData([FieldPath(["memberNames", uid]): name], forDocument: chat)
                    return nil
                }
            } catch {
                return isRefused(error)
            }
        }
        return true
    }

    private func isRefused(_ error: Error) -> Bool {
        let error = error as NSError
        return error.domain == FirestoreErrorDomain
            && error.code == FirestoreErrorCode.Code.permissionDenied.rawValue
    }
}
