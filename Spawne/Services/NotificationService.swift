//
//  NotificationService.swift
//  Spawne
//

import Foundation
import FirebaseFirestore

@MainActor
final class NotificationService {

    static let shared = NotificationService()

    private let database = Firestore.firestore()

    private init() {}

    private func notifications(for userId: String) -> CollectionReference {
        database
            .collection("users")
            .document(userId)
            .collection("notifications")
    }

    // MARK: Real-time listener

    // `added` holds only notifications that arrived from the server since the last update
    func listenToNotifications(
        userId: String,
        onChange: @escaping (_ items: [NotificationItem], _ added: [NotificationItem]) -> Void,
        onError: @escaping (Error) -> Void
    ) -> ListenerRegistration {

        notifications(for: userId)
            .order(by: "createdAt", descending: true)
            .limit(to: 50)
            .addSnapshotListener { snapshot, error in

                if let error {
                    Task { @MainActor in onError(error) }
                    return
                }

                guard let snapshot else {
                    return
                }

                let items = snapshot.documents.compactMap { document in
                    try? document.data(as: NotificationItem.self, with: .estimate)
                }

                let added = snapshot.documentChanges
                    .filter { $0.type == .added && !$0.document.metadata.hasPendingWrites }
                    .compactMap { try? $0.document.data(as: NotificationItem.self, with: .estimate) }

                Task { @MainActor in onChange(items, added) }
            }
    }

    // MARK: Writes

    func markAsRead(_ item: NotificationItem, userId: String) async throws {
        guard let id = item.id, !item.isRead else {
            return
        }

        try await notifications(for: userId)
            .document(id)
            .updateData(["isRead": true])
    }

    func markChatNotificationsAsRead(chatId: String, userId: String) async throws {
        let unread = try await notifications(for: userId)
            .whereField("chatId", isEqualTo: chatId)
            .whereField("isRead", isEqualTo: false)
            .getDocuments()

        guard !unread.documents.isEmpty else {
            return
        }

        let batch = database.batch()

        for document in unread.documents {
            batch.updateData(["isRead": true], forDocument: document.reference)
        }

        try await batch.commit()
    }

    func markAllAsRead(_ items: [NotificationItem], userId: String) async throws {
        let unreadIds = items.filter { !$0.isRead }.compactMap(\.id)

        guard !unreadIds.isEmpty else {
            return
        }

        let batch = database.batch()

        for id in unreadIds {
            batch.updateData(["isRead": true], forDocument: notifications(for: userId).document(id))
        }

        try await batch.commit()
    }

    // Added to the sender's batch so the alert is saved with the message.
    // For a production app, move this to a Cloud Function that also sends a push notification.
    func addMessageNotification(
        to recipientId: String,
        from senderName: String,
        text: String,
        chatId: String,
        messageId: String,
        in batch: WriteBatch
    ) throws {

        let item = NotificationItem(
            category: .friends,
            title: "\(senderName) sent you a message",
            body: text,
            chatId: chatId
        )

        try batch.setData(from: item, forDocument: notifications(for: recipientId).document(messageId))
    }

}
