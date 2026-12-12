//
//  NotificationModel.swift
//  Spawne
//

import Foundation
import FirebaseFirestore

nonisolated enum NotificationCategory: String, Codable {
    case friends
    case games
    case rewards
}

// Firestore: users/{userId}/notifications/{notificationId}
nonisolated struct NotificationItem: Identifiable, Codable {
    @DocumentID var id: String? = nil
    var category: NotificationCategory
    var title: String
    var body: String
    var isRead: Bool = false
    var chatId: String? = nil
    @ServerTimestamp var createdAt: Date? = nil
}
