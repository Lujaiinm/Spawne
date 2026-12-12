import Combine
import FirebaseAuth
import FirebaseFirestore
import Foundation

struct FriendPlayer: Identifiable {
    let id: String
    let name: String
    let handle: String
    let activity: String
    let isPlaying: Bool
}

@MainActor
final class FriendsService: ObservableObject {
    enum Connection: String {
        case incoming, outgoing, friend
    }

    enum Action {
        case send, accept, remove
    }

    @Published private(set) var players: [FriendPlayer] = []
    @Published private(set) var connections: [String: Connection] = [:]
    @Published var errorMessage: String?

    private var authListener: AuthStateDidChangeListenerHandle?
    private var listeners: [ListenerRegistration] = []
    private var session = UUID()
    private var opening = UUID()
    private var triedGuestSignIn = false
    private var activeUID: String?

    func start() {
        guard authListener == nil else { return }

        triedGuestSignIn = false
        let token = UUID()
        opening = token

        authListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            let uid = user?.uid

            Task { @MainActor in
                guard let self,
                      self.opening == token,
                      Auth.auth().currentUser?.uid == uid else { return }

                if let uid {
                    guard self.activeUID != uid else { return }

                    self.triedGuestSignIn = true
                    self.reset()
                    self.activeUID = uid
                    await self.connect(uid, token: self.session)
                } else {
                    self.reset()
                    guard !self.triedGuestSignIn else { return }

                    self.triedGuestSignIn = true
                    do {
                        _ = try await Auth.auth().signInAnonymously()
                    } catch {
                        if self.opening == token {
                            self.errorMessage = error.localizedDescription
                        }
                    }
                }
            }
        }
    }

    func stop() {
        opening = UUID()

        if let authListener {
            Auth.auth().removeStateDidChangeListener(authListener)
        }

        authListener = nil
        reset()
    }

    private func reset() {
        session = UUID()
        listeners.forEach { $0.remove() }
        listeners.removeAll()
        players = []
        connections = [:]
        activeUID = nil
    }

    private func connect(_ uid: String, token: UUID) async {
        let db = Firestore.firestore()
        let directory = db.collection("spawnePlayersPublic")

        do {
            let profile = try? await db.collection("users")
                .document(uid)
                .getDocument()

            guard session == token,
                  Auth.auth().currentUser?.uid == uid else { return }

            let fields = profile?.data() ?? [:]

            let name = fields["displayName"] as? String
                ?? fields["name"] as? String
                ?? fields["username"] as? String
                ?? Auth.auth().currentUser?.displayName
                ?? "Player \(uid.prefix(5))"

            let handle = fields["handle"] as? String
                ?? fields["username"] as? String
                ?? "@\(uid.prefix(6))"

            try await directory.document(uid).setData([
                "name": String(name.prefix(60)),
                "handle": String(handle.prefix(60)),
                "activity": String((fields["activity"] as? String ?? "").prefix(80)),
                "isPlaying": fields["isPlaying"] as? Bool
                    ?? (fields["status"] as? String == "playing")
            ])

            guard session == token else { return }

            let playersListener = directory.addSnapshotListener { [weak self] snapshot, error in
                let rows: [FriendPlayer] = snapshot?.documents
                    .filter { $0.documentID != uid }
                    .map { document in
                        let data = document.data()
                        return FriendPlayer(
                            id: document.documentID,
                            name: data["name"] as? String ?? "Player",
                            handle: data["handle"] as? String ?? "",
                            activity: data["activity"] as? String ?? "",
                            isPlaying: data["isPlaying"] as? Bool ?? false
                        )
                    } ?? []

                Task { @MainActor in
                    guard let self, self.session == token else { return }

                    if let error {
                        self.errorMessage = error.localizedDescription
                        return
                    }

                    self.players = rows.sorted {
                        $0.name.localizedStandardCompare($1.name) == .orderedAscending
                    }
                }
            }

            listeners.append(playersListener)

            let connectionsListener = db.collection("users")
                .document(uid)
                .collection("connections")
                .addSnapshotListener { [weak self] snapshot, error in
                    let rows = snapshot?.documents.map { document in
                        (document.documentID, document.data()["state"] as? String ?? "")
                    } ?? []

                    Task { @MainActor in
                        guard let self, self.session == token else { return }

                        if let error {
                            self.errorMessage = error.localizedDescription
                            return
                        }

                        var result: [String: Connection] = [:]
                        for (id, state) in rows {
                            result[id] = Connection(rawValue: state)
                        }
                        self.connections = result
                    }
                }

            listeners.append(connectionsListener)
        } catch {
            if session == token {
                errorMessage = error.localizedDescription
            }
        }
    }

    func change(_ action: Action, for player: FriendPlayer) async {
        guard let uid = activeUID,
              Auth.auth().currentUser?.uid == uid else { return }

        let token = session
        let db = Firestore.firestore()
        let users = db.collection("users")

        let mine = users.document(uid)
            .collection("connections")
            .document(player.id)

        let theirs = users.document(player.id)
            .collection("connections")
            .document(uid)

        let batch = db.batch()

        switch action {
        case .send:
            batch.setData(["state": "outgoing"], forDocument: mine)
            batch.setData(["state": "incoming"], forDocument: theirs)

        case .accept:
            batch.setData(["state": "friend"], forDocument: mine)
            batch.setData(["state": "friend"], forDocument: theirs)

        case .remove:
            batch.deleteDocument(mine)
            batch.deleteDocument(theirs)
        }

        do {
            try await batch.commit()
        } catch {
            if session == token {
                errorMessage = error.localizedDescription
            }
        }
    }
}
