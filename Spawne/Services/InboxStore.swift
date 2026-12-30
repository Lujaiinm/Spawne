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

    @Published private(set) var history: [NotificationItem] = []
    @Published private(set) var unread: [NotificationItem] = []
    @Published private(set) var isLoading = true
    @Published private(set) var markingAllRead = false
    @Published private(set) var errorMessage = ""
    @Published var toast: ToastData?
    @Published var pendingChatId: String?

    var unreadNotifications: Int { unread.count }
    var activeChatId: String?

    private var userID: String?
    private var historyListener: ListenerRegistration?
    private var unreadListener: ListenerRegistration?
    private var generation = UUID()
    private var serverUnreadIDs: Set<String>?
    private var awaitingFirstUnread = false
    private var queuedToastIDs: Set<String> = []
    private var toastTask: Task<Void, Never>?
    private var lastToastTime: ContinuousClock.Instant?

    private init() {}

    func start() {
        guard let id = AuthService.shared.currentUserId else { return }
        if userID != id {
            stop()
            awaitingFirstUnread = true
        }
        guard historyListener == nil, unreadListener == nil else { return }
        userID = id
        let session = generation

        historyListener = NotificationService.shared.listen(userId: id, unreadOnly: false) { [weak self] items, _ in
            guard let self, self.isCurrent(session) else { return }
            self.history = items
            self.isLoading = false
        } onError: { [weak self] error in self?.fail(error, session: session) }

        unreadListener = NotificationService.shared.listen(userId: id, unreadOnly: true) { [weak self] items, isServer in
            guard let self, self.isCurrent(session) else { return }
            self.updateUnread(items, isServer: isServer)
        } onError: { [weak self] error in self?.fail(error, session: session) }
    }

    func retry() {
        disconnect()
        errorMessage = ""
        isLoading = history.isEmpty
        start()
    }

    func stop() {
        disconnect()
        userID = nil
        history = []
        unread = []
        errorMessage = ""
        isLoading = true
        markingAllRead = false
        toast = nil
        awaitingFirstUnread = false
        lastToastTime = nil
        pendingChatId = nil
        activeChatId = nil
    }

    func markAllRead() async {
        guard let userID, isCurrent(generation), !markingAllRead else { return }
        markingAllRead = true
        let session = generation
        defer { if isCurrent(session) { markingAllRead = false } }
        do {
            try await NotificationService.shared.markAllAsRead(userId: userID)
        } catch {
            if isCurrent(session) { errorMessage = error.friendlyDescription(action: "mark notifications as read") }
        }
    }

    func open(_ item: NotificationItem) {
        guard let userID, isCurrent(generation) else { return }
        if let chatId = item.chatId { pendingChatId = chatId }
        let session = generation
        Task {
            do {
                try await NotificationService.shared.markAsRead(item, userId: userID)
            } catch {
                if isCurrent(session) { errorMessage = error.friendlyDescription(action: "mark this notification as read") }
            }
        }
    }

    func open(_ data: ToastData) {
        if let item = unread.first(where: { $0.id == data.notificationID }) {
            open(item)
        } else if let chatId = data.chatId {
            pendingChatId = chatId
        }
    }

    private func updateUnread(_ items: [NotificationItem], isServer: Bool) {
        unread = items.sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
        let ids = Set(unread.compactMap(\.id))
        if let displayedID = toast?.notificationID, !ids.contains(displayedID) {
            toast = nil
        }
        guard isServer else { return }

        let newlyUnread = serverUnreadIDs.map { ids.subtracting($0) } ?? (awaitingFirstUnread ? ids : [])
        serverUnreadIDs = ids
        awaitingFirstUnread = false
        queuedToastIDs.formIntersection(ids)
        queuedToastIDs.formUnion(newlyUnread)
        guard !queuedToastIDs.isEmpty, toastTask == nil else { return }

        // Coalesce bursts locally while keeping every alert available in Inbox.
        let session = generation
        let now = ContinuousClock.now
        let earliest = lastToastTime?.advanced(by: .seconds(3)) ?? now
        toastTask = Task {
            do { try await Task.sleep(until: max(earliest, now.advanced(by: .milliseconds(450)))) }
            catch { return }
            guard isCurrent(session) else { return }
            toastTask = nil
            showQueuedToast()
        }
    }

    private func showQueuedToast() {
        let pending = unread.filter { item in
            guard let id = item.id, queuedToastIDs.contains(id) else { return false }
            return item.chatId == nil || item.chatId != activeChatId
        }
        queuedToastIDs.removeAll()
        guard let newest = pending.first else { return }
        lastToastTime = .now
        if pending.count == 1 {
            toast = ToastData(style: newest.category.style, title: newest.title, message: newest.body,
                              chatId: newest.chatId, notificationID: newest.id)
        } else {
            toast = ToastData(style: newest.category.style, title: "\(pending.count) unread notifications",
                              message: newest.title, chatId: newest.chatId, notificationID: newest.id)
        }
    }

    private func isCurrent(_ session: UUID) -> Bool {
        generation == session && userID != nil && userID == AuthService.shared.currentUserId
    }

    private func fail(_ error: Error, session: UUID) {
        guard isCurrent(session) else { return }
        disconnect()
        isLoading = false
        errorMessage = error.friendlyDescription(action: "load notifications")
    }

    private func disconnect() {
        generation = UUID()
        historyListener?.remove()
        unreadListener?.remove()
        historyListener = nil
        unreadListener = nil
        serverUnreadIDs = nil
        toastTask?.cancel()
        toastTask = nil
        queuedToastIDs.removeAll()
        markingAllRead = false
    }
}
