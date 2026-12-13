//
//  ChatModel.swift
//  Spawne
//

import Foundation
import FirebaseFirestore

// Firestore: chats/{chatId}
nonisolated struct ChatThread: Identifiable, Codable {
    @DocumentID var id: String? = nil
    var name: String
    var isGroup: Bool
    var memberIds: [String]
    var memberNames: [String: String]
    var lastMessage: String
    var lastSenderId: String
    var lastSenderName: String
    var lastMessageAt: Date?
    var unreadCounts: [String: Int]

    func otherMemberIds(for userId: String) -> [String] {
        memberIds.filter { $0 != userId }
    }

    // Groups use their own name, direct chats show the other person's name
    func title(for userId: String) -> String {
        if isGroup {
            return name
        }
        let friendId = otherMemberIds(for: userId).first ?? ""
        return memberNames[friendId] ?? "Player"
    }

    func unreadCount(for userId: String) -> Int {
        unreadCounts[userId] ?? 0
    }

    func preview(for userId: String) -> String {
        if lastSenderId == userId {
            return "You: \(lastMessage)"
        }
        if isGroup && !lastSenderName.isEmpty {
            return "\(lastSenderName): \(lastMessage)"
        }
        return lastMessage
    }
}

// Firestore: chats/{chatId}/messages/{messageId}
nonisolated struct ChatMessage: Identifiable, Codable {
    @DocumentID var id: String? = nil
    var senderId: String
    var senderName: String
    var text: String
    @ServerTimestamp var sentAt: Date? = nil
}
