import SwiftUI
import Foundation
import Combine
import FirebaseAuth
import FirebaseFirestore

// Listeners are scoped to the authenticated account. Only verified progress
// documents determine ownership; no points or existing user fields are written.
@MainActor
final class MajlisTreasureService: ObservableObject {
    @Published private(set) var events: Set<String> = []
    @Published private(set) var equipped: Set<MajlisTreasure> = []
    @Published private(set) var ready = false
    @Published private(set) var saving = false
    @Published var issue: String?
    @Published var newUnlocks: [MajlisTreasure] = []

    private let db = Firestore.firestore()
    private var progressListener: ListenerRegistration?
    private var settingsListener: ListenerRegistration?
    private var account: String?
    private var generation = UUID()
    private var progressLoaded = false
    private var settingsLoaded = false
    private var inFlight: Set<String> = []

    var owned: Set<MajlisTreasure> { MajlisTreasure.unlocked(from: events) }
    var displayed: Set<MajlisTreasure> { equipped.intersection(owned) }

    func start(for uid: String) {
        guard account != uid || progressListener == nil || settingsListener == nil else { return }
        stop()
        account = uid
        let token = generation
        let user = db.collection("users").document(uid)
        progressListener = user.collection("majlisProgress")
            .addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, error in
                Task { @MainActor in
                    guard let self, self.generation == token else { return }
                    if let error {
                        self.issue = error.localizedDescription
                        self.progressLoaded = false
                        self.ready = false
                        return
                    }
                    guard let snapshot, !snapshot.metadata.isFromCache,
                          !snapshot.metadata.hasPendingWrites else { return }
                    let before = self.owned
                    self.events = Set(snapshot.documents.map(\.documentID))
                    if self.progressLoaded {
                        let unlocked = self.owned.subtracting(before)
                        self.newUnlocks.append(contentsOf: MajlisTreasure.allCases.filter { unlocked.contains($0) })
                    }
                    self.progressLoaded = true
                    self.ready = self.settingsLoaded
                }
            }
        settingsListener = user.collection("majlisSettings").document("decoration")
            .addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, error in
                Task { @MainActor in
                    guard let self, self.generation == token else { return }
                    if let error {
                        self.issue = error.localizedDescription
                        self.settingsLoaded = false
                        self.ready = false
                        return
                    }
                    guard let snapshot, !snapshot.metadata.isFromCache,
                          !snapshot.metadata.hasPendingWrites else { return }
                    let ids = snapshot.data()?["items"] as? [String] ?? []
                    self.equipped = Set(ids.compactMap(MajlisTreasure.init(rawValue:)))
                    self.settingsLoaded = true
                    self.ready = self.progressLoaded
                }
            }
    }

    func stop() {
        generation = UUID()
        progressListener?.remove()
        settingsListener?.remove()
        progressListener = nil
        settingsListener = nil
        account = nil
        events = []
        equipped = []
        newUnlocks = []
        progressLoaded = false
        settingsLoaded = false
        ready = false
        saving = false
        issue = nil
        inFlight = []
    }

    func recordVisit(_ room: MajlisDestination) {
        record(event: room.rawValue, roomID: room.rawValue, messageID: "")
    }

    // Call only for a real message from the current user. Rules independently
    // verify senderId and the room message document; the client cannot invent proof.
    func recordMessage(room: MajlisDestination, id: String, text: String) {
        record(event: "first-chat", roomID: room.rawValue, messageID: id)
        if text == MajlisTreasure.samboosa.hospitalityText || text == MajlisTreasure.dallah.hospitalityText {
            record(event: "hospitality", roomID: room.rawValue, messageID: id)
        }
    }

    private func record(event: String, roomID: String, messageID: String) {
        guard let uid = account, Auth.auth().currentUser?.uid == uid,
              progressLoaded, !events.contains(event), !inFlight.contains(event) else { return }
        let token = generation
        inFlight.insert(event)
        let ref = db.collection("users").document(uid).collection("majlisProgress").document(event)
        Task { @MainActor in
            defer { if generation == token { inFlight.remove(event) } }
            do {
                _ = try await db.runTransaction { transaction, errorPointer in
                    do {
                        if try transaction.getDocument(ref).exists { return nil }
                        transaction.setData([
                            "roomId": roomID, "messageId": messageID,
                            "createdAt": FieldValue.serverTimestamp()
                        ], forDocument: ref)
                        return nil
                    } catch {
                        errorPointer?.pointee = error as NSError
                        return nil
                    }
                }
            } catch {
                if generation == token { issue = error.localizedDescription }
            }
        }
    }

    func toggle(_ item: MajlisTreasure) {
        guard ready, !saving, owned.contains(item), let uid = account,
              Auth.auth().currentUser?.uid == uid else { return }
        let token = generation
        let id = item.rawValue
        let ref = db.collection("users").document(uid).collection("majlisSettings").document("decoration")
        saving = true
        issue = nil
        Task { @MainActor in
            defer { if generation == token { saving = false } }
            do {
                let result = try await db.runTransaction { transaction, errorPointer in
                    do {
                        let snapshot = try transaction.getDocument(ref)
                        var ids = Set(snapshot.data()?["items"] as? [String] ?? [])
                        if ids.contains(id) { ids.remove(id) } else { ids.insert(id) }
                        let sorted = ids.sorted()
                        transaction.setData(["items": sorted, "updatedAt": FieldValue.serverTimestamp()], forDocument: ref)
                        return sorted
                    } catch {
                        errorPointer?.pointee = error as NSError
                        return nil
                    }
                }
                if generation == token, let ids = result as? [String] {
                    equipped = Set(ids.compactMap(MajlisTreasure.init(rawValue:)))
                }
            } catch {
                if generation == token { issue = error.localizedDescription }
            }
        }
    }
}
