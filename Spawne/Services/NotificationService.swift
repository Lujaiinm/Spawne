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

    func listen(
        userId: String,
        unreadOnly: Bool,
        onChange: @escaping ([NotificationItem], Bool) -> Void,
        onError: @escaping (Error) -> Void
    ) -> ListenerRegistration {
        let collection = notifications(for: userId)
        let query = unreadOnly
            ? collection.whereField("isRead", isEqualTo: false)
            : collection.order(by: "createdAt", descending: true).limit(to: 50)

        return query.addSnapshotListener(includeMetadataChanges: true) { snapshot, error in
            if let error {
                Task { @MainActor in onError(error) }
                return
            }
            guard let snapshot else { return }
            let items = snapshot.documents.compactMap {
                try? $0.data(as: NotificationItem.self, with: .estimate)
            }
            let isServer = !snapshot.metadata.isFromCache && !snapshot.metadata.hasPendingWrites
            Task { @MainActor in onChange(items, isServer) }
        }
    }

    // MARK: Writes

    func markAsRead(_ item: NotificationItem, userId: String) async throws {
        guard let id = item.id, !item.isRead else { return }
        try await notifications(for: userId).document(id).updateData(["isRead": true])
    }

    func markChatNotificationsAsRead(chatId: String, userId: String) async throws {
        let unread = try await notifications(for: userId)
            .whereField("chatId", isEqualTo: chatId)
            .getDocuments(source: .server)
        try await markRead(unread.documents.filter { ($0.data()["isRead"] as? Bool) != true })
    }

    func markAllAsRead(userId: String) async throws {
        let unread = try await notifications(for: userId)
            .whereField("isRead", isEqualTo: false)
            .getDocuments(source: .server)
        try await markRead(unread.documents)
    }

    private func markRead(_ documents: [QueryDocumentSnapshot]) async throws {
        for offset in stride(from: 0, to: documents.count, by: 400) {
            let batch = database.batch()
            for document in documents.dropFirst(offset).prefix(400) {
                batch.updateData(["isRead": true], forDocument: document.reference)
            }
            try await batch.commit()
        }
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
