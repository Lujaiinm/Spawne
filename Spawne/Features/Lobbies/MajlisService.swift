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

        let trimmed = playerName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? "Player \(uid.prefix(5))" : trimmed

        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let activeSlot = try transaction.getDocument(slot)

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
        let field = FieldPath(["members", uid, control.rawValue])

        try await room.updateData([field: enabled])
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

                do {
                    let rooms = try snapshot.documents.map { document in
                        try document.data(as: MajlisRoom.self)
                    }
                    onChange(.success(rooms))
                } catch {
                    onChange(.failure(error))
                }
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
