//
//  MajlisService.swift
//  Spawne
//
//  Created by Aesha on 12/12/2026.
//

import FirebaseAuth
import FirebaseFirestore
import Foundation

struct MajlisMember: Codable {
    var name: String
    var isMuted: Bool
    var handRaised: Bool

    private nonisolated enum CodingKeys: String, CodingKey { case name, isMuted, handRaised }
}

extension MajlisMember {
    /// Older builds could save a member without a name. Fill the gap so the room still loads.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? "Player"
        isMuted = try values.decodeIfPresent(Bool.self, forKey: .isMuted) ?? false
        handRaised = try values.decodeIfPresent(Bool.self, forKey: .handRaised) ?? false
    }
}

struct MajlisRoom: Codable, Identifiable {
    @DocumentID var id: String?
    var name: String
    var subtitle: String
    var capacity: Int
    var members: [String: MajlisMember]
}

enum MajlisDestination: String, CaseIterable {
    case gaming = "majlis-gaming"
    case lateNight = "majlis-late-night"
    case bahrain = "majlis-bahrain"

    var name: String {
        switch self {
        case .gaming: return "Gaming Majlis"
        case .lateNight: return "Late Night Queue"
        case .bahrain: return "Bahrain Players"
        }
    }

    var subtitle: String {
        switch self {
        case .gaming: return "Arabic + English"
        case .lateNight: return "Chill games"
        case .bahrain: return "Local community"
        }
    }
}

enum MajlisError: LocalizedError {
    case signedOut
    case alreadyInAnotherRoom
    case roomFull
    case roomUnavailable

    var errorDescription: String? {
        switch self {
        case .signedOut:
            return "Sign in before joining Majlis."
        case .alreadyInAnotherRoom:
            return "Leave your current Majlis room first."
        case .roomFull:
            return "All six seats are taken."
        case .roomUnavailable:
            return "This Majlis room could not be loaded."
        }
    }
}

struct MajlisService {
    private let db = Firestore.firestore()

    private func majlisSlot(for uid: String) -> DocumentReference {
        db.collection("users")
            .document(uid)
            .collection("spawneRoomSlots")
            .document("majlis")
    }

    func join(_ destination: MajlisDestination, playerName: String) async throws {
        guard let uid = Auth.auth().currentUser?.uid else {
            throw MajlisError.signedOut
        }

        let roomID = destination.rawValue
        let roomName = destination.name
        let subtitle = destination.subtitle
        let room = db.collection("lobbies").document(roomID)
        let slot = majlisSlot(for: uid)

        let user = db.collection("users").document(uid)

        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let activeSlot = try transaction.getDocument(slot)
                let name = try PlayerIdentity.read(transaction, user: user, fallback: playerName)

                if activeSlot.exists,
                   activeSlot.data()?["roomId"] as? String != roomID {
                    throw MajlisError.alreadyInAnotherRoom
                }

                let snapshot = try transaction.getDocument(room)
                let member: [String: Any] = [
                    "name": name,
                    "isMuted": false,
                    "handRaised": false
                ]

                if snapshot.exists {
                    guard let data = snapshot.data(),
                          data["kind"] as? String == "majlis",
                          let capacity = data["capacity"] as? Int,
                          var members = data["members"] as? [String: [String: Any]]
                    else {
                        throw MajlisError.roomUnavailable
                    }

                    if members[uid] == nil {
                        guard members.count < capacity else {
                            throw MajlisError.roomFull
                        }

                        members[uid] = member
                        transaction.updateData(["members": members], forDocument: room)
                    }
                } else {
                    // The first player opens the room and takes one seat.
                    transaction.setData([
                        "kind": "majlis",
                        "name": roomName,
                        "subtitle": subtitle,
                        "capacity": 6,
                        "members": [uid: member]
                    ], forDocument: room)
                }

                if !activeSlot.exists {
                    transaction.setData(["roomId": roomID], forDocument: slot)
                }

                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }

    func leave(_ destination: MajlisDestination) async throws {
        guard let uid = Auth.auth().currentUser?.uid else {
            throw MajlisError.signedOut
        }

        let roomID = destination.rawValue
        let room = db.collection("lobbies").document(roomID)
        let slot = majlisSlot(for: uid)

        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let activeSlot = try transaction.getDocument(slot)
                guard activeSlot.data()?["roomId"] as? String == roomID else {
                    return nil
                }

                let snapshot = try transaction.getDocument(room)

                if snapshot.exists {
                    guard let data = snapshot.data(),
                          data["kind"] as? String == "majlis",
                          var members = data["members"] as? [String: [String: Any]]
                    else {
                        throw MajlisError.roomUnavailable
                    }

                    if members.removeValue(forKey: uid) != nil {
                        transaction.updateData(["members": members], forDocument: room)
                    }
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

extension MajlisService {
    enum MemberControl: String {
        case isMuted
        case handRaised
    }

    func setControl(
        _ control: MemberControl,
        enabled: Bool,
        in destination: MajlisDestination
    ) async throws {
        guard let uid = Auth.auth().currentUser?.uid else {
            throw MajlisError.signedOut
        }

        let room = db.collection("lobbies").document(destination.rawValue)

        // Same check as the party lobbies: a tap after leaving must not add back a nameless member.
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let members = try transaction.getDocument(room).data()?["members"] as? [String: Any]
                if members?[uid] != nil {
                    let field = FieldPath(["members", uid, control.rawValue])
                    transaction.updateData([field: enabled], forDocument: room)
                }
            } catch {
                errorPointer?.pointee = error as NSError
            }
            return nil
        }
    }
}

extension MajlisService {
    func listenToRooms(
        onChange: @escaping (Result<[MajlisRoom], Error>) -> Void
    ) -> ListenerRegistration {
        db.collection("lobbies")
            .whereField("kind", isEqualTo: "majlis")
            .addSnapshotListener { snapshot, error in
                if let error {
                    onChange(.failure(error))
                    return
                }

                guard let snapshot else { return }

                // Skip a room that cannot be read instead of hiding every other room.
                onChange(.success(snapshot.documents.compactMap { try? $0.data(as: MajlisRoom.self) }))
            }
    }
}

struct MajlisChatMessage: Identifiable {
    let id: String
    let senderID: String
    let senderName: String
    let text: String
}

extension MajlisService {
    func sendMessage(
        _ text: String,
        id messageID: String,
        in destination: MajlisDestination
    ) async throws {
        guard let uid = Auth.auth().currentUser?.uid else {
            throw MajlisError.signedOut
        }

        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, body.count <= 500 else {
            throw NSError(
                domain: "MajlisChat",
                code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey: "Enter a message of 1 to 500 characters."
                ]
            )
        }

        let roomID = destination.rawValue
        let room = db.collection("lobbies").document(roomID)
        let message = db.collection("chats").document(roomID)
            .collection("messages").document(messageID)

        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let roomSnapshot = try transaction.getDocument(room)

                guard let members = roomSnapshot.data()?["members"]
                        as? [String: [String: Any]],
                      let name = members[uid]?["name"] as? String else {
                    throw MajlisError.roomUnavailable
                }

                // Retrying the same send uses the same document.
                let existing = try transaction.getDocument(message)
                if existing.exists {
                    guard existing.data()?["senderId"] as? String == uid,
                          existing.data()?["text"] as? String == body else {
                        throw NSError(
                            domain: "MajlisChat",
                            code: 2,
                            userInfo: [
                                NSLocalizedDescriptionKey: "Please try sending again."
                            ]
                        )
                    }
                    return nil
                }

                transaction.setData([
                    "senderId": uid,
                    "senderName": name,
                    "text": body,
                    "createdAt": FieldValue.serverTimestamp()
                ], forDocument: message)

                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }

    func listenToMessages(
        in destination: MajlisDestination,
        onChange: @escaping (Result<[MajlisChatMessage], Error>) -> Void
    ) -> ListenerRegistration {
        db.collection("chats").document(destination.rawValue)
            .collection("messages")
            .order(by: "createdAt", descending: true)
            .limit(to: 50)
            .addSnapshotListener { snapshot, error in
                if let error {
                    onChange(.failure(error))
                    return
                }

                guard let snapshot else { return }

                let messages: [MajlisChatMessage] = snapshot.documents
                    .reversed()
                    .compactMap { document in
                        let data = document.data()
                        guard let senderID = data["senderId"] as? String,
                              let senderName = data["senderName"] as? String,
                              let text = data["text"] as? String else {
                            return nil
                        }

                        return MajlisChatMessage(
                            id: document.documentID,
                            senderID: senderID,
                            senderName: senderName,
                            text: text
                        )
                    }

                onChange(.success(messages))
            }
    }
}
