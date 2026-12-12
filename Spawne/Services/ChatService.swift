//
//  ChatService.swift
//  Spawne
//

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

        // One batch so the message, chat preview and alerts are saved together
        let batch = database.batch()

        try batch.setData(
            from: message,
            forDocument: chatReference.collection("messages").document()
        )

        var chatUpdate: [String: Any] = [
            "lastMessage": text,
            "lastSenderId": userId,
            "lastSenderName": senderName,
            "lastMessageAt": FieldValue.serverTimestamp()
        ]

        for memberId in chat.otherMemberIds(for: userId) {
            chatUpdate["unreadCounts.\(memberId)"] = FieldValue.increment(Int64(1))

            try NotificationService.shared.addMessageNotification(
                to: memberId,
                from: senderName,
                text: text,
                chatId: chatId,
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

    // MARK: Sample data for a new account

    func createSampleChatsIfNeeded(userId: String) async throws {

        let existing = try await chats
            .whereField("memberIds", arrayContains: userId)
            .limit(to: 1)
            .getDocuments()

        guard existing.isEmpty else {
            return
        }

        // Uses the name from the profile screen (users/{userId}.displayName)
        let savedName = (try? await ProfileAndTournamentService.shared.loadProfile())?.displayName ?? ""
        let myName = savedName.isEmpty ? "Player" : savedName

        let names = [
            userId: myName,
            "zayed": "Zayed",
            "maya": "Maya",
            "omar": "Omar",
            "sara": "Sara"
        ]

        let samples: [SampleChat] = [
            SampleChat(key: "squad", name: "Squad Zero", friendIds: ["zayed", "maya", "omar"], messages: [
                ("zayed", "Who's up for Warzone tonight?", 30),
                (userId, "Me, give me 10 minutes", 29),
                ("omar", "Count me in too", 27),
                ("maya", "Lobby is open, join us", 1)
            ]),
            SampleChat(key: "zayed", name: "", friendIds: ["zayed"], messages: [
                (userId, "GG last night", 20),
                ("zayed", "That clutch was wild", 12)
            ]),
            SampleChat(key: "maya", name: "", friendIds: ["maya"], messages: [
                ("maya", "Sent a clip", 60)
            ]),
            SampleChat(key: "tournament", name: "Tournament Team", friendIds: ["sara", "maya", "omar"], messages: [
                ("sara", "Check-in starts at 7:30", 1440)
            ])
        ]

        let batch = database.batch()

        for sample in samples {

            let memberIds = [userId] + sample.friendIds
            let chatReference = chats.document("\(userId)_\(sample.key)")

            for (senderId, text, minutesAgo) in sample.messages {
                let message = ChatMessage(
                    senderId: senderId,
                    senderName: names[senderId] ?? "Player",
                    text: text,
                    sentAt: Date().addingTimeInterval(-Double(minutesAgo) * 60)
                )
                try batch.setData(from: message, forDocument: chatReference.collection("messages").document())
            }

            guard let last = sample.messages.last else {
                continue
            }

            let lastFromFriend = last.senderId != userId

            let chat = ChatThread(
                name: sample.name,
                isGroup: sample.friendIds.count > 1,
                memberIds: memberIds,
                memberNames: names.filter { memberIds.contains($0.key) },
                lastMessage: last.text,
                lastSenderId: last.senderId,
                lastSenderName: names[last.senderId] ?? "Player",
                lastMessageAt: Date().addingTimeInterval(-Double(last.minutesAgo) * 60),
                unreadCounts: [userId: lastFromFriend ? 1 : 0]
            )
            try batch.setData(from: chat, forDocument: chatReference)
        }

        try await batch.commit()
    }
}

private struct SampleChat {
    let key: String
    let name: String
    let friendIds: [String]
    let messages: [(senderId: String, text: String, minutesAgo: Int)]
}
