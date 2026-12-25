import Combine
import Foundation
import FirebaseFirestore

private enum FirestoreCode {
    static let domain = "FIRFirestoreErrorDomain"
    static let permissionDenied = 7
    static let unavailable = 14
    static let unauthenticated = 16
}

extension Error {
    func friendlyDescription(action: String) -> String {
        let nsError = self as NSError

        if nsError.domain == FirestoreCode.domain {
            if nsError.code == FirestoreCode.permissionDenied {
                return "You don't have permission to \(action). Ask the team to check the Firestore rules."
            }
            if nsError.code == FirestoreCode.unavailable {
                return "Can't reach the server. Check your connection and try again."
            }
            if nsError.code == FirestoreCode.unauthenticated {
                return "You're not signed in yet. Try again in a moment."
            }
        }

        return "Unable to \(action): \(localizedDescription)"
    }
}

@MainActor
final class InboxStore: ObservableObject {

    static let shared = InboxStore()

    @Published private(set) var unreadNotifications = 0
    @Published private(set) var errorMessage = ""
    @Published var toast: ToastData?
    @Published var pendingChatId: String?

    var activeChatId: String?

    private var listener: ListenerRegistration?
    private var isStarting = false
    private var hasLoaded = false

    private init() {}

    func start() {
        guard listener == nil, !isStarting else {
            return
        }

        isStarting = true

        Task {
            defer { isStarting = false }

            do {
                let userId = try await AuthService.shared.signInIfNeeded()
                listen(userId: userId)
            } catch {
                errorMessage = error.friendlyDescription(action: "load notifications")
            }
        }
    }

    func retry() {
        stop()
        start()
    }

    func stop() {
        listener?.remove()
        listener = nil
        hasLoaded = false
        unreadNotifications = 0
        errorMessage = ""
    }

    func open(_ data: ToastData) {
        if let chatId = data.chatId {
            pendingChatId = chatId
        }
    }

    private func listen(userId: String) {
        listener?.remove()
        hasLoaded = false

        listener = NotificationService.shared.listenToNotifications(userId: userId) { [weak self] items, added in
            guard let self else {
                return
            }

            self.errorMessage = ""
            self.unreadNotifications = items.filter { !$0.isRead }.count

            // The first update holds existing notifications, so only toast later ones.
            // Messages for the chat that is already open are not toasted.
            if self.hasLoaded,
               let newest = added.first(where: { $0.chatId == nil || $0.chatId != self.activeChatId }) {
                self.toast = ToastData(
                    style: newest.category.style,
                    title: newest.title,
                    message: newest.body,
                    chatId: newest.chatId
                )
            }

            self.hasLoaded = true
        } onError: { [weak self] error in
            guard let self else {
                return
            }

            self.errorMessage = error.friendlyDescription(action: "load notifications")
            self.listener?.remove()
            self.listener = nil
        }
    }
}
