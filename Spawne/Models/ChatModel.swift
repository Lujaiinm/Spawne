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
    var lastMessageId: String? = nil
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

nonisolated enum ChatMediaType: String, Codable {
    case image, video

    var label: String { self == .image ? "Photo" : "Video" }

    func deliveryURL(_ value: String?) -> URL? {
        guard let value, value.utf8.count <= 2048, let url = URL(string: value),
              url.scheme == "https", url.host == "res.cloudinary.com",
              url.user == nil, url.password == nil, url.port == nil,
              url.path.hasPrefix("/yrd9kv1p/\(rawValue)/upload/") else { return nil }
        return url
    }
}

// MARK: - Shared Post Preview Naba

nonisolated struct SharedPostPreview: Codable {
    var postId: String
    var authorName: String
    var content: String
    var game: String
    var mediaURL: String?
    var mediaType: String?
}

// Firestore: chats/{chatId}/messages/{messageId}
nonisolated struct ChatMessage: Identifiable, Codable {
    @DocumentID var id: String? = nil
    var senderId: String
    var senderName: String
    var text: String
    var mediaType: ChatMediaType? = nil
    var mediaURL: String? = nil
    var sharedPost: SharedPostPreview? = nil
    @ServerTimestamp var sentAt: Date? = nil
}
