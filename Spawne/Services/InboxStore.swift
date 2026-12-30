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

    @Published private(set) var chats: [ChatThread] = []
    @Published private(set) var isLoadingChats = true
    @Published private(set) var chatError = ""
    @Published private(set) var history: [NotificationItem] = []
    @Published private(set) var unread: [NotificationItem] = []
    @Published private(set) var isLoading = true
    @Published private(set) var markingAllRead = false
    @Published private(set) var errorMessage = ""
    @Published var toast: ToastData?
    @Published var pendingChatId: String?

    var visibleUnread: [NotificationItem] { unread + missingChatAlerts }
    var unreadNotifications: Int { visibleUnread.count }

    func unreadCount(for chat: ChatThread) -> Int {
        guard let chatID = chat.id else { return 0 }
        return visibleUnread.lazy.filter { $0.chatId == chatID }.count
    }

    // Older messages can have a thread badge but no corresponding alert.
    private var missingChatAlerts: [NotificationItem] {
        guard let userID else { return [] }
        let knownIDs = Set((history + unread).compactMap(\.id))
        let knownChats = Set((history + unread).compactMap(\.chatId))
        return chats.compactMap { chat in
            guard let chatID = chat.id, chat.unreadCount(for: userID) > 0,
                  !chat.lastMessage.isEmpty, chat.lastSenderId != userID,
                  chat.lastMessageId.map({ !knownIDs.contains($0) }) ?? !knownChats.contains(chatID),
                  !unread.contains(where: { $0.chatId == chatID }) else { return nil }

            var item = NotificationItem(category: .friends, title: chat.title(for: userID),
                                        body: chat.lastMessage, chatId: chatID, createdAt: chat.lastMessageAt)
            item.id = "thread-preview-" + chatID
            return item
        }
    }
    var activeChatId: String?

    private var userID: String?
    private var chatTask: Task<Void, Never>?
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
        if chatTask == nil { watchChats(id, session: session) }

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

    private func watchChats(_ userID: String, session: UUID) {
        isLoadingChats = chats.isEmpty
        chatError = ""
        chatTask = Task {
            for await result in ChatService.shared.conversations(for: userID) {
                guard !Task.isCancelled, isCurrent(session) else { return }
                isLoadingChats = false
                switch result {
                case .success(let threads): chats = threads
                case .failure(let error): chatError = error.friendlyDescription(action: "load messages")
                }
            }
        }
    }

    func retryChats() {
        guard let userID, isCurrent(generation) else { return }
        chatTask?.cancel()
        watchChats(userID, session: generation)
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
        chats = []
        isLoadingChats = true
        chatError = ""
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
            let fallbackChatIDs = missingChatAlerts.compactMap(\.chatId)
            try await NotificationService.shared.markAllAsRead(userId: userID)
            for chatID in fallbackChatIDs {
                guard isCurrent(session) else { return }
                try await ChatService.shared.markAsRead(chatId: chatID, userId: userID)
            }
        } catch {
            if isCurrent(session) { errorMessage = error.friendlyDescription(action: "mark notifications as read") }
        }
    }

    func open(_ item: NotificationItem) {
        guard let userID, isCurrent(generation) else { return }
        if let chatId = item.chatId { pendingChatId = chatId }
        if item.id?.hasPrefix("thread-preview-") == true { return }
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
        isLoading = false
        errorMessage = error.friendlyDescription(action: "load notifications")
    }

    private func disconnect() {
        generation = UUID()
        chatTask?.cancel()
        chatTask = nil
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
