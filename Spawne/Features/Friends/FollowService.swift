import Combine
import FirebaseAuth
import FirebaseFirestore
import Foundation

/// Directed follows are independent of mutual friend requests.
@MainActor
final class FollowService: ObservableObject {
    @Published private(set) var followers: Set<String> = []
    @Published private(set) var following: Set<String> = []
    @Published private(set) var pending: Set<String> = []
    @Published private(set) var followersLoaded = false
    @Published private(set) var followingLoaded = false
    @Published private(set) var loadError: String?
    @Published var actionError: String?

    var isReady: Bool { followersLoaded && followingLoaded && loadError == nil }
    private var authListener: AuthStateDidChangeListenerHandle?
    private var listeners: [ListenerRegistration] = []
    private var opening = UUID()
    private var session = UUID()
    private var uid: String?

    func start() {
        guard authListener == nil else { return }
        let token = UUID()
        opening = token
        authListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            let id = user?.uid
            Task { @MainActor in
                guard let self, self.opening == token,
                      Auth.auth().currentUser?.uid == id else { return }
                self.reset()
                guard let id else { return } // Existing app/FriendsService handles sign-in.
                self.uid = id
                self.connect(id, token: self.session)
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
        uid = nil
        followers = []; following = []; pending = []
        followersLoaded = false; followingLoaded = false
        loadError = nil; actionError = nil
    }

    private func connect(_ id: String, token: UUID) {
        let user = Firestore.firestore().collection("users").document(id)
        for collection in ["followers", "following"] {
            let listener = user.collection(collection).addSnapshotListener { [weak self] snapshot, error in
                let ids = Set(snapshot?.documents.map(\.documentID) ?? [])
                Task { @MainActor in
                    guard let self, self.session == token,
                          Auth.auth().currentUser?.uid == id else { return }
                    if let error {
                        self.loadError = error.localizedDescription
                        if collection == "followers" { self.followersLoaded = false }
                        else { self.followingLoaded = false }
                        return
                    }
                    guard snapshot != nil else { return }
                    if collection == "followers" {
                        self.followers = ids; self.followersLoaded = true
                    } else {
                        self.following = ids; self.followingLoaded = true
                    }
                }
            }
            listeners.append(listener)
        }
    }

    func setFollowing(_ enabled: Bool, playerID: String) async {
        guard isReady, let uid, Auth.auth().currentUser?.uid == uid,
              playerID != uid, !playerID.isEmpty, !playerID.contains("/"),
              !pending.contains(playerID), following.contains(playerID) != enabled else { return }
        let token = session
        pending.insert(playerID)
        defer { if session == token { pending.remove(playerID) } }
        let db = Firestore.firestore()
        let users = db.collection("users")
        let mine = users.document(uid).collection("following").document(playerID)
        let theirs = users.document(playerID).collection("followers").document(uid)
        let batch = db.batch()
        if enabled {
            batch.setData(["createdAt": FieldValue.serverTimestamp()], forDocument: mine)
            batch.setData(["createdAt": FieldValue.serverTimestamp()], forDocument: theirs)
        } else {
            batch.deleteDocument(mine)
            batch.deleteDocument(theirs)
        }
        do { try await batch.commit() }
        catch { if session == token { actionError = error.localizedDescription } }
    }
}
