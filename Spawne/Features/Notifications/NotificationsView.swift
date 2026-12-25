import SwiftUI
import FirebaseFirestore

extension NotificationCategory {
    var style: ToastStyle {
        switch self {
        case .friends:
            return .message
        case .games:
            return .invite
        case .rewards:
            return .reward
        }
    }
}

enum NotificationFilter: String, CaseIterable {
    case all = "All"
    case unread = "Unread"
    case friends = "Friends"
    case games = "Games"
}

struct NotificationsView: View {
    var showsBackButton: Bool = true

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var inbox = InboxStore.shared

    // MARK: Firebase states

    @State private var items: [NotificationItem] = []
    @State private var userId: String?
    @State private var listener: ListenerRegistration?
    @State private var isLoading = true
    @State private var errorMessage = ""

    // MARK: UI states

    @State private var filter: NotificationFilter = .all
    @State private var toast: ToastData? = nil

    private var visibleItems: [NotificationItem] {
        items.filter { item in
            switch filter {
            case .all:
                return true
            case .unread:
                return !item.isRead
            case .friends:
                return item.category == .friends
            case .games:
                return item.category == .games
            }
        }
    }

    var body: some View {
        ZStack {
            ChatPalette.background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    Rectangle()
                        .fill(ChatPalette.border)
                        .frame(height: 1)
                        .padding(.horizontal, -18)
                    filterPills

                    if !errorMessage.isEmpty {
                        Text(errorMessage)
                            .font(.system(size: 14))
                            .foregroundColor(.red)
                        Button("Retry") {
                            Task { await loadNotifications() }
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(ChatPalette.accentText)
                    }

                    notificationList

                    #if DEBUG
                    toastPreviewCard
                    #endif
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 120)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toast($toast)
        .task {
            await loadNotifications()
        }
        .onDisappear {
            listener?.remove()
            listener = nil
        }
    }

    // MARK: Firebase - Load notifications

    private func loadNotifications() async {
        errorMessage = ""
        isLoading = items.isEmpty

        do {
            let uid = try await AuthService.shared.signInIfNeeded()

            guard !Task.isCancelled else {
                return
            }

            userId = uid

            listener?.remove()
            listener = NotificationService.shared.listenToNotifications(userId: uid) { items, _ in
                self.items = items
                isLoading = false
            } onError: { error in
                errorMessage = error.friendlyDescription(action: "load notifications")
                isLoading = false
                listener?.remove()
                listener = nil
            }

        } catch {
            errorMessage = error.friendlyDescription(action: "load notifications")
            isLoading = false
        }
    }

    // MARK: Firebase - Mark as read

    private func markAsRead(_ item: NotificationItem) {
        guard let userId else {
            return
        }

        Task {
            do {
                try await NotificationService.shared.markAsRead(item, userId: userId)
            } catch {
                errorMessage = error.friendlyDescription(action: "update this notification")
            }
        }
    }

    private func open(_ item: NotificationItem) {
        markAsRead(item)

        if let chatId = item.chatId {
            inbox.pendingChatId = chatId
        }
    }

    private func markAllRead() {
        guard let userId else {
            return
        }

        Task {
            do {
                try await NotificationService.shared.markAllAsRead(items, userId: userId)
            } catch {
                errorMessage = error.friendlyDescription(action: "update notifications")
            }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showsBackButton {
                Button(action: {
                    dismiss()
                }) {
                    Circle()
                        .fill(ChatPalette.card)
                        .frame(width: 40, height: 40)
                        .overlay(
                            Circle().stroke(ChatPalette.border, lineWidth: 1)
                        )
                        .overlay(
                            Image(systemName: "chevron.left")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white)
                        )
                }
                .accessibilityLabel("Back")
            }
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("YOUR ALERTS")
                        .font(.system(size: 13, weight: .semibold))
                        .tracking(2.5)
                        .foregroundColor(ChatPalette.muted)
                    Text("Notifications")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundColor(.white)
                }
                Spacer()
                Button(action: {
                    markAllRead()
                }) {
                    Text("Mark all read")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(ChatPalette.accentText)
                }
                .padding(.bottom, 6)
            }
        }
    }

    private var filterPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(NotificationFilter.allCases, id: \.self) { option in
                    Button(action: {
                        filter = option
                    }) {
                        Text(option.rawValue)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(filter == option ? Color.black : Color.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(filter == option ? ChatPalette.blue : ChatPalette.card)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(ChatPalette.border, lineWidth: filter == option ? 0 : 1)
                            )
                    }
                }
            }
        }
    }

    // MARK: Notification list

    private var notificationList: some View {
        VStack(spacing: 0) {
            if isLoading {
                ProgressView()
                    .tint(ChatPalette.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 50)
            } else if visibleItems.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "bell.slash")
                        .font(.system(size: 36))
                        .foregroundColor(ChatPalette.muted)
                    Text("You're all caught up")
                        .font(.system(size: 15))
                        .foregroundColor(ChatPalette.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 50)
            } else {
                ForEach(visibleItems) { item in
                    Button(action: {
                        open(item)
                    }) {
                        notificationRow(item)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
    }

    private func notificationRow(_ item: NotificationItem) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 16) {
                Circle()
                    .fill(item.category.style.tint.opacity(0.18))
                    .frame(width: 52, height: 52)
                    .overlay(
                        Image(systemName: item.category.style.icon)
                            .font(.system(size: 20))
                            .foregroundColor(item.category.style.tint)
                    )

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(item.title)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.leading)
                        Spacer()
                        Text(item.createdAt?.shortTimeAgo ?? "")
                            .font(.system(size: 14))
                            .foregroundColor(ChatPalette.muted)
                    }
                    Text(item.body)
                        .font(.system(size: 15))
                        .foregroundColor(ChatPalette.muted)
                        .multilineTextAlignment(.leading)
                }

                if !item.isRead {
                    Circle()
                        .fill(ChatPalette.blue)
                        .frame(width: 10, height: 10)
                        .padding(.top, 8)
                }
            }
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle()
                .fill(ChatPalette.divider)
                .frame(height: 1)
        }
    }

    private var toastPreviewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Toast Preview")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.white)
            Text("Tap a button to see the reusable banner")
                .font(.system(size: 14))
                .foregroundColor(ChatPalette.muted)

            HStack(spacing: 10) {
                toastButton(label: "Message") {
                    toast = ToastData(style: .message, title: "Maya", message: "Lobby is open, join us")
                }
                toastButton(label: "Invite") {
                    toast = ToastData(style: .invite, title: "Majlis table invite", message: "Sara invited you to join her party room")
                }
            }
            HStack(spacing: 10) {
                toastButton(label: "Success") {
                    toast = ToastData(style: .success, title: "Checked in", message: "You're registered for Weekly Championship")
                }
                toastButton(label: "Warning") {
                    toast = ToastData(style: .warning, title: "Connection lost", message: "Trying to reconnect to chat...")
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ChatPalette.card)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(ChatPalette.border, lineWidth: 1)
        )
        .padding(.top, 10)
    }

    private func toastButton(label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(ChatPalette.accentText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(ChatPalette.field)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(ChatPalette.border, lineWidth: 1)
                )
        }
    }
}

#Preview {
    NavigationStack {
        NotificationsView()
    }
    .preferredColorScheme(.dark)
}
