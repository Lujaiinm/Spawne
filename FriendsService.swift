import Combine
import FirebaseAuth
import FirebaseFirestore
import Foundation

// Display names and gamertags are independent. Only publish the two approved fields.
struct PlayerIdentity: Sendable {
    let name: String
    let handle: String

    nonisolated init(uid: String, fields: [String: Any], fallback: String = "") {
        func first(_ keys: [String], or defaultValue: String) -> String {
            for key in keys {
                if let raw = fields[key] as? String {
                    let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !value.isEmpty { return String(value.prefix(60)) }
                }
            }
            return defaultValue
        }
        let oldName = fallback.trimmingCharacters(in: .whitespacesAndNewlines)
        name = first(["displayName", "username"], or: oldName.isEmpty ? "Player \(uid.prefix(5))" : String(oldName.prefix(60)))
        handle = first(["gamertag", "handle"], or: "@\(uid.prefix(6))")
    }

    nonisolated static func isRetiredDemoCard(_ fields: [String: Any]) -> Bool {
        let name = fields["name"] as? String
        let handle = (fields["handle"] as? String)?.lowercased()
        return (name == "Omar (Demo)" && handle == "@omarr-demo") ||
            (name == "Maya (Demo)" && handle == "@mayaplays-demo")
    }

    nonisolated static func read(_ transaction: Transaction, user: DocumentReference,
                                 fallback: String) throws -> String {
        let fields = try transaction.getDocument(user).data() ?? [:]
        return PlayerIdentity(uid: user.documentID, fields: fields, fallback: fallback).name
    }
}

struct FriendPlayer: Identifiable {
    let id: String
    let name: String
    let handle: String
    let activity: String
    let isPlaying: Bool
}

@MainActor
final class FriendsService: ObservableObject {
    enum Connection: String { case incoming, outgoing, friend }
    enum Action { case send, accept, remove }

    @Published private(set) var players: [FriendPlayer] = []
    @Published private(set) var connections: [String: Connection] = [:]
    @Published private(set) var hasSharedCard = false
    @Published private(set) var directoryLoaded = false
    @Published private(set) var connectionsLoaded = false
    @Published private(set) var loadError: String?
    @Published private(set) var pendingPlayerIDs: Set<String> = []
    @Published var errorMessage: String?

    var isReady: Bool { directoryLoaded && connectionsLoaded && loadError == nil }
    var visibleFriendCount: Int { players.filter { connections[$0.id] == .friend }.count }

    private var authListener: AuthStateDidChangeListenerHandle?
    private var listeners: [ListenerRegistration] = []
    private var session = UUID()
    private var opening = UUID()
    private var activeUID: String?
    private var presenceRefresh: Task<Void, Never>?
    private var directoryPlayers: [FriendPlayer] = []
    private var presenceSession = UUID()

    func start() {
        guard authListener == nil else { return }
        let token = UUID()
        opening = token
        authListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            let uid = user?.uid
            Task { @MainActor in
                guard let self, self.opening == token,
                      Auth.auth().currentUser?.uid == uid else { return }
                guard let uid else {
                    self.reset()
                    return
                }
                guard self.activeUID != uid else { return }
                self.reset()
                self.activeUID = uid
                self.connect(uid, token: self.session)
            }
        }
    }

    func stop() {
        opening = UUID()
        if let authListener { Auth.auth().removeStateDidChangeListener(authListener) }
        authListener = nil
        reset()
    }

    func retry() { stop(); start() }

    private func reset() {
        session = UUID()
        listeners.forEach { $0.remove() }
        listeners.removeAll()
        presenceRefresh?.cancel()
        presenceRefresh = nil
        presenceSession = UUID()
        directoryPlayers = []
        players = []
        connections = [:]
        hasSharedCard = false
        directoryLoaded = false
        connectionsLoaded = false
        loadError = nil
        pendingPlayerIDs = []
        errorMessage = nil
        activeUID = nil
    }

    private func connect(_ uid: String, token: UUID) {
        let db = Firestore.firestore()
        let directory = db.collection("spawnePlayersPublic")
        let playersListener = directory.addSnapshotListener { [weak self] snapshot, error in
            let sharedCard = snapshot?.documents.contains { $0.documentID == uid } == true
            let rows: [FriendPlayer] = snapshot?.documents
                .filter { document in
                    document.documentID != uid &&
                        !PlayerIdentity.isRetiredDemoCard(document.data())
                }
                .map { document in
                    let data = document.data()
                    return FriendPlayer(id: document.documentID,
                                        name: data["name"] as? String ?? "Player",
                                        handle: data["handle"] as? String ?? "",
                                        activity: "",
                                        isPlaying: false)
                } ?? []
            Task { @MainActor in
                guard let self, self.session == token else { return }
                if let error {
                    self.directoryLoaded = false
                    self.loadError = error.localizedDescription
                    return
                }
                guard snapshot != nil else { return }
                self.hasSharedCard = sharedCard
                self.directoryPlayers = rows.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                self.directoryLoaded = true
                self.refreshActivity()
            }
        }
        listeners.append(playersListener)

        let connectionsListener = db.collection("users").document(uid).collection("connections")
            .addSnapshotListener { [weak self] snapshot, error in
                let rows = snapshot?.documents.map {
                    ($0.documentID, $0.data()["state"] as? String ?? "")
                } ?? []
                Task { @MainActor in
                    guard let self, self.session == token else { return }
                    if let error {
                        self.connectionsLoaded = false
                        self.loadError = error.localizedDescription
                        return
                    }
                    guard snapshot != nil else { return }
                    var result: [String: Connection] = [:]
                    for (id, state) in rows { result[id] = Connection(rawValue: state) }
                    self.connections = result
                    self.connectionsLoaded = true
                    self.refreshActivity()
                }
            }
        listeners.append(connectionsListener)
    }

    // Refresh authorized activity while Social is visible. Permission changes
    // are picked up on the next refresh; denied reads clear the status.
    private func refreshActivity() {
        presenceRefresh?.cancel()
        let token = UUID()
        presenceSession = token
        let rows = directoryPlayers
        players = rows
        guard directoryLoaded, connectionsLoaded, let uid = activeUID else { return }
        presenceRefresh = Task { [weak self] in
            while !Task.isCancelled {
                var updated: [FriendPlayer] = []
                for row in rows {
                    guard !Task.isCancelled, Auth.auth().currentUser?.uid == uid else { return }
                    let shared = await PlayerPresence.readShared(for: row.id)
                    let status = shared?.effectiveStatus
                    let message = shared?.effectiveMessage ?? ""
                    let activity = [status?.rawValue ?? "", message]
                        .filter { !$0.isEmpty }.joined(separator: " · ")
                    updated.append(FriendPlayer(id: row.id, name: row.name, handle: row.handle,
                                                activity: activity, isPlaying: status == .inGame))
                }
                guard let self, self.presenceSession == token,
                      !Task.isCancelled, Auth.auth().currentUser?.uid == uid else { return }
                self.players = updated
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    func sharePlayerCard() async throws {
        guard isReady, let uid = activeUID, Auth.auth().currentUser?.uid == uid else {
            throw NSError(domain: "Friends", code: 2, userInfo: [NSLocalizedDescriptionKey: "Load your account before sharing your card."])
        }
        let token = session
        let db = Firestore.firestore()
        let user = db.collection("users").document(uid)
        let card = db.collection("spawnePlayersPublic").document(uid)
        // A simultaneous profile edit must not be overwritten by a stale refresh.
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let fields = try transaction.getDocument(user).data() ?? [:]
                guard Auth.auth().currentUser?.uid == uid else { throw CancellationError() }
                guard fields["isPrivate"] as? Bool != true else {
                    throw NSError(domain: "Friends", code: 1, userInfo: [
                        NSLocalizedDescriptionKey: "Turn off Private profile before sharing your player card."
                    ])
                }
                let identity = PlayerIdentity(uid: uid, fields: fields)
                let cardFields: [String: Any] = [
                    "name": identity.name, "handle": identity.handle,
                    "activity": "",
                    "isPlaying": false
                ]
                transaction.setData(cardFields, forDocument: card, merge: true)
                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
        guard session == token, Auth.auth().currentUser?.uid == uid else { throw CancellationError() }
    }

    func change(_ action: Action, for player: FriendPlayer) async {
        guard isReady, let uid = activeUID, Auth.auth().currentUser?.uid == uid,
              player.id != uid, !pendingPlayerIDs.contains(player.id) else { return }
        // Client-side guards improve UX only. Existing Firestore rules must enforce paired transitions.
        switch action {
        case .send: guard hasSharedCard, connections[player.id] == nil else { return }
        case .accept: guard connections[player.id] == .incoming else { return }
        case .remove: guard connections[player.id] == .friend else { return }
        }
        let token = session
        pendingPlayerIDs.insert(player.id)
        defer { if session == token { pendingPlayerIDs.remove(player.id) } }
        let db = Firestore.firestore()
        let users = db.collection("users")
        let mine = users.document(uid).collection("connections").document(player.id)
        let theirs = users.document(player.id).collection("connections").document(uid)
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
            if session == token { errorMessage = error.localizedDescription }
        }
    }
}
