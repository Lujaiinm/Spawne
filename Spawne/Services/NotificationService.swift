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
        in batch: WriteBatch
    ) throws {

        let item = NotificationItem(
            category: .friends,
            title: "\(senderName) sent you a message",
            body: text,
            chatId: chatId
        )

        try batch.setData(from: item, forDocument: notifications(for: recipientId).document())
    }

    // MARK: Sample data for a new account

    func createSampleNotificationsIfNeeded(userId: String) async throws {

        let existing = try await notifications(for: userId)
            .limit(to: 1)
            .getDocuments()

        guard existing.isEmpty else {
            return
        }

        let hour: TimeInterval = 3600

        let samples = [
            NotificationItem(category: .friends, title: "Maya sent you a message", body: "Lobby is open, join us", createdAt: Date().addingTimeInterval(-120)),
            NotificationItem(category: .games, title: "Tournament starts soon", body: "Spawne Weekly Championship begins Sat 8:00 PM. Check in now.", createdAt: Date().addingTimeInterval(-900)),
            NotificationItem(category: .friends, title: "Lina sent a friend request", body: "Accept to start playing together.", createdAt: Date().addingTimeInterval(-hour)),
            NotificationItem(category: .rewards, title: "Streak extended", body: "You're on a 12-day streak. Claim today's reward.", isRead: true, createdAt: Date().addingTimeInterval(-3 * hour)),
            NotificationItem(category: .games, title: "Majlis table invite", body: "Sara invited you to join the Majlis party room.", isRead: true, createdAt: Date().addingTimeInterval(-5 * hour)),
            NotificationItem(category: .rewards, title: "Level up!", body: "You reached level 14 and unlocked a new badge.", isRead: true, createdAt: Date().addingTimeInterval(-24 * hour))
        ]

        let batch = database.batch()

        for item in samples {
            try batch.setData(from: item, forDocument: notifications(for: userId).document())
        }

        try await batch.commit()
    }
}
