//
//  ChatService.swift
//  Spawne
//

import CryptoKit
import Foundation
import FirebaseFirestore

@MainActor
final class ChatService {

    static let shared = ChatService()

    private let database = Firestore.firestore()

    private init() {}

    private var chats: CollectionReference {
        database.collection("chats")
    }

    // MARK: Real-time listeners

    func listenToChats(
        userId: String,
        onChange: @escaping ([ChatThread]) -> Void,
        onError: @escaping (Error) -> Void
    ) -> ListenerRegistration {

        chats
            .whereField("memberIds", arrayContains: userId)
            .addSnapshotListener { snapshot, error in

                if let error {
                    Task { @MainActor in onError(error) }
                    return
                }

                let threads = snapshot?.documents.compactMap { document in
                    try? document.data(as: ChatThread.self, with: .estimate)
                } ?? []

                // Sorted on the device so Firestore doesn't need a composite index
                let sorted = threads.sorted {
                    ($0.lastMessageAt ?? .distantPast) > ($1.lastMessageAt ?? .distantPast)
                }

                Task { @MainActor in onChange(sorted) }
            }
    }

    func listenToMessages(
        chatId: String,
        onChange: @escaping ([ChatMessage]) -> Void,
        onError: @escaping (Error) -> Void
    ) -> ListenerRegistration {

        chats
            .document(chatId)
            .collection("messages")
            .order(by: "sentAt")
            .addSnapshotListener { snapshot, error in

                if let error {
                    Task { @MainActor in onError(error) }
                    return
                }

                // .estimate fills in the time for messages that haven't reached the server yet
                let messages = snapshot?.documents.compactMap { document in
                    try? document.data(as: ChatMessage.self, with: .estimate)
                } ?? []

                Task { @MainActor in onChange(messages) }
            }
    }

    func fetchChat(chatId: String) async throws -> ChatThread {
        try await chats
            .document(chatId)
            .getDocument()
            .data(as: ChatThread.self, with: .estimate)
    }

    // MARK: Writes

    func sendMessage(
        _ text: String,
        in chat: ChatThread,
        from userId: String
    ) async throws {

        guard let chatId = chat.id else {
            return
        }

        let senderName = chat.memberNames[userId] ?? "Player"
        let chatReference = chats.document(chatId)
        let message = ChatMessage(senderId: userId, senderName: senderName, text: text)
        let messageRef = chatReference.collection("messages").document()

        // One batch so the message, chat preview and alerts are saved together
        let batch = database.batch()

        try batch.setData(
            from: message,
            forDocument: messageRef
        )

        var chatUpdate: [String: Any] = [
            "lastMessage": text,
            "lastSenderId": userId,
            "lastSenderName": senderName,
            "lastMessageAt": FieldValue.serverTimestamp(),
            "lastMessageId": messageRef.documentID
        ]

        for memberId in chat.otherMemberIds(for: userId) {
            chatUpdate["unreadCounts.\(memberId)"] = FieldValue.increment(Int64(1))

            try NotificationService.shared.addMessageNotification(
                to: memberId,
                from: senderName,
                text: text,
                chatId: chatId,
                messageId: messageRef.documentID,
                in: batch
            )
        }

        batch.updateData(chatUpdate, forDocument: chatReference)

        try await batch.commit()
    }

    func markAsRead(chatId: String, userId: String) async throws {
        try await chats
            .document(chatId)
            .updateData(["unreadCounts.\(userId)": 0])
    }

    // Reads the status saved by the activity status screen (users/{userId}.status)
    func fetchPresence(userId: String) async -> PresenceState {
        let document = try? await database
            .collection("users")
            .document(userId)
            .getDocument()

        let status = document?.data()?["status"] as? String

        return status.flatMap(PresenceState.init(rawValue:)) ?? .offline
    }

    // MARK: Start a conversation

    func listPlayers(excluding userId: String) async throws -> [ChatMember] {
        let docs = try await database.collection("spawnePlayersPublic").getDocuments()
        return docs.documents.compactMap { doc in
            guard doc.documentID != userId,
                  let name = doc.data()["name"] as? String, !name.isEmpty else { return nil }
            return ChatMember(id: doc.documentID, name: name, handle: doc.data()["handle"] as? String ?? "")
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func sharePlayerCard(userId: String) async throws {
        let profile = try await ProfileAndTournamentService.shared.loadProfile()
        let name = profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !profile.isPrivate else {
            throw ChatStartError.publicProfileRequired
        }
        let directory = database.collection("spawnePlayersPublic").document(userId)
        guard !(try await directory.getDocument()).exists else { return }
        try await directory.setData([
            "name": String(name.prefix(100)),
            "handle": String(profile.gamertag.prefix(100)),
            "activity": "",
            "isPlaying": false
        ])
    }

    func startChat(userId: String, players: [ChatMember], groupName: String?) async throws -> ChatThread {
        let isGroup = groupName != nil
        let members = ([userId] + players.map(\.id)).sorted()
        guard Set(members).count == members.count,
              isGroup ? (3...8).contains(members.count) : members.count == 2 else {
            throw ChatStartError.invalidPlayers
        }

        let reference: DocumentReference
        if isGroup {
            reference = chats.document("group_" + UUID().uuidString)
        } else {
            let encoded = try JSONEncoder().encode(members)
            let key = SHA256.hash(data: encoded).map { String(format: "%02x", $0) }.joined()
            reference = chats.document("direct_" + key)
        }

        let profile = try await ProfileAndTournamentService.shared.loadProfile()
        let myName = profile.displayName.isEmpty ? "Player" : String(profile.displayName.prefix(100))
        var names = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0.name) })
        names[userId] = myName
        let name = String((groupName ?? "").prefix(80))
        let data: [String: Any] = [
            "name": name,
            "isGroup": isGroup,
            "memberIds": members,
            "memberNames": names,
            "lastMessage": "",
            "lastSenderId": "",
            "lastSenderName": "",
            "lastMessageAt": FieldValue.serverTimestamp(),
            "unreadCounts": [:] as [String: Int]
        ]
        if !isGroup,
           let existing = try? await reference.getDocument().data(as: ChatThread.self, with: .estimate) {
            return existing
        }
        do {
            try await reference.setData(data)
        } catch {
            if !isGroup,
               let existing = try? await reference.getDocument().data(as: ChatThread.self, with: .estimate) {
                return existing
            }
            throw error
        }
        return try await reference.getDocument().data(as: ChatThread.self, with: .estimate)
    }
}

private enum ChatStartError: LocalizedError {
    case invalidPlayers
    case publicProfileRequired

    var errorDescription: String? {
        switch self {
        case .invalidPlayers: "Choose valid players for this conversation."
        case .publicProfileRequired: "Add a display name and turn off Private profile before sharing your player card."
        }
    }
}
