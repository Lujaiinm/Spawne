//
//  LobbyService.swift
//  Spawne
//
//  Created by Aesha Janahi on 12/12/2026.
//
import Foundation
import FirebaseAuth
import FirebaseFirestore
import FirebaseFirestore

struct LobbyMember: Codable {
    var name: String
    var isReady: Bool
}

struct PartyLobby: Codable, Identifiable {
    @DocumentID var id: String?

    var name: String
    var game: String
    var category: String
    var region: String
    var capacity: Int
    var ownerUID: String

    // Each key is a player's Firebase Authentication UID.
    var members: [String: LobbyMember]
}
enum LobbyError: LocalizedError {
    case signedOut
    case missingDetails
    case invalidCapacity
    case alreadyInLobby
    case lobbyUnavailable
    case lobbyFull

    var errorDescription: String? {
        switch self {
        case .signedOut:
            return "Sign in before creating or joining a lobby."
        case .missingDetails:
            return "Enter a lobby name, game, category, and region."
        case .invalidCapacity:
            return "Choose a capacity between 2 and 12 players."
        case .alreadyInLobby:
            return "Leave your current party lobby first."
        case .lobbyUnavailable:
            return "This lobby is no longer available."
        case .lobbyFull:
            return "This lobby is full."
        }
    }
}

struct LobbyService {
    private let db = Firestore.firestore()

    // Returns the new lobby ID so PlayHubView can open it.
    func createLobby(
        name: String,
        game: String,
        category: String,
        region: String,
        capacity: Int,
        playerName: String
    ) async throws -> String {
        guard let uid = Auth.auth().currentUser?.uid else {
            throw LobbyError.signedOut
        }

        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let game = game.trimmingCharacters(in: .whitespacesAndNewlines)
        let category = category.trimmingCharacters(in: .whitespacesAndNewlines)
        let region = region.trimmingCharacters(in: .whitespacesAndNewlines)

        guard ![name, game, category, region].contains("") else {
            throw LobbyError.missingDetails
        }

        guard (2...12).contains(capacity) else {
            throw LobbyError.invalidCapacity
        }

        let lobby = db.collection("lobbies").document()
        let slot = partySlot(for: uid)
        let memberName = displayName(playerName, uid: uid)

        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let currentSlot = try transaction.getDocument(slot)
                guard !currentSlot.exists else {
                    throw LobbyError.alreadyInLobby
                }

                transaction.setData([
                    "kind": "party",
                    "name": name,
                    "game": game,
                    "category": category,
                    "region": region,
                    "capacity": capacity,
                    "ownerUID": uid,
                    "members": [
                        uid: ["name": memberName, "isReady": false]
                    ],
                    "createdAt": FieldValue.serverTimestamp()
                ], forDocument: lobby)

                transaction.setData(["roomId": lobby.documentID], forDocument: slot)
                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }

        return lobby.documentID
    }

    func joinLobby(id: String, playerName: String) async throws {
        guard let uid = Auth.auth().currentUser?.uid else {
            throw LobbyError.signedOut
        }

        guard !id.isEmpty, !id.contains("/") else {
            throw LobbyError.lobbyUnavailable
        }

        let lobby = db.collection("lobbies").document(id)
        let slot = partySlot(for: uid)
        let memberName = displayName(playerName, uid: uid)

        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let currentSlot = try transaction.getDocument(slot)
                let room = try transaction.getDocument(lobby)

                guard let data = room.data(),
                      data["kind"] as? String == "party",
                      let capacity = data["capacity"] as? Int,
                      var members = data["members"] as? [String: [String: Any]]
                else {
                    throw LobbyError.lobbyUnavailable
                }

                if currentSlot.exists,
                   currentSlot.data()?["roomId"] as? String != id {
                    throw LobbyError.alreadyInLobby
                }

                if members[uid] == nil {
                    guard members.count < capacity else {
                        throw LobbyError.lobbyFull
                    }

                    members[uid] = ["name": memberName, "isReady": false]
                    transaction.updateData(["members": members], forDocument: lobby)
                }

                if !currentSlot.exists {
                    transaction.setData(["roomId": id], forDocument: slot)
                }

                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }

    private func partySlot(for uid: String) -> DocumentReference {
        db.collection("users")
            .document(uid)
            .collection("spawneRoomSlots")
            .document("party")
    }

    private func displayName(_ value: String, uid: String) -> String {
        let name = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Player \(uid.prefix(5))" : name
    }
}

extension LobbyService {
    func setReady(lobbyID: String, isReady: Bool) async throws {
        guard let uid = Auth.auth().currentUser?.uid else {
            throw LobbyError.signedOut
        }

        guard !lobbyID.isEmpty, !lobbyID.contains("/") else {
            throw LobbyError.lobbyUnavailable
        }

        let lobby = db.collection("lobbies").document(lobbyID)
        let readyField = FieldPath(["members", uid, "isReady"])

        try await lobby.updateData([readyField: isReady])
    }

    func leaveLobby(id: String) async throws {
        guard let uid = Auth.auth().currentUser?.uid else {
            throw LobbyError.signedOut
        }

        guard !id.isEmpty, !id.contains("/") else {
            throw LobbyError.lobbyUnavailable
        }

        let lobby = db.collection("lobbies").document(id)
        let slot = partySlot(for: uid)

        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let activeSlot = try transaction.getDocument(slot)

                // If the player already left, a second tap is harmless.
                guard activeSlot.data()?["roomId"] as? String == id else {
                    return nil
                }

                let snapshot = try transaction.getDocument(lobby)

                guard let data = snapshot.data(),
                      data["kind"] as? String == "party",
                      let owner = data["ownerUID"] as? String,
                      var members = data["members"] as? [String: [String: Any]],
                      members.removeValue(forKey: uid) != nil else {
                    throw LobbyError.lobbyUnavailable
                }

                if let nextMember = members.keys.sorted().first {
                    let newOwner = owner == uid ? nextMember : owner
                    transaction.updateData([
                        "members": members,
                        "ownerUID": newOwner
                    ], forDocument: lobby)
                } else {
                    transaction.deleteDocument(lobby)
                }

                transaction.deleteDocument(slot)
                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }
}

extension LobbyService {
    func listenToLobbies(
        onChange: @escaping (Result<[PartyLobby], Error>) -> Void
    ) -> ListenerRegistration {
        db.collection("lobbies")
            .whereField("kind", isEqualTo: "party")
            .addSnapshotListener { snapshot, error in
                if let error {
                    onChange(.failure(error))
                    return
                }

                guard let snapshot else { return }

                do {
                    let lobbies = try snapshot.documents.map { document in
                        try document.data(as: PartyLobby.self)
                    }

                    let sorted = lobbies.sorted {
                        $0.name.localizedStandardCompare($1.name) == .orderedAscending
                    }

                    onChange(.success(sorted))
                } catch {
                    onChange(.failure(error))
                }
            }
    }
}
