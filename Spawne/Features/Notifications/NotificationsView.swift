import SwiftUI

extension NotificationCategory {
    var style: ToastStyle {
        switch self {
        case .friends: .message
        case .games: .invite
        case .rewards: .reward
        }
    }
}

struct InboxBell: View {
    @ObservedObject private var inbox = InboxStore.shared

    var body: some View {
        Image(systemName: "bell")
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(PT.text)
            .frame(width: 44, height: 44)
            .background(PT.card, in: Circle())
            .overlay(Circle().strokeBorder(PT.stroke))
            .overlay(alignment: .topTrailing) {
                if inbox.unreadNotifications > 0 {
                    Text(inbox.unreadNotifications > 99 ? "99+" : "\(inbox.unreadNotifications)")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(.black)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(ChatPalette.blue, in: Capsule())
                }
            }
            .accessibilityLabel("Notifications")
            .accessibilityValue("\(inbox.unreadNotifications) unread")
    }
}

struct NotificationsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var inbox = InboxStore.shared
    @State private var onlyUnread = false

    private var visibleItems: [NotificationItem] {
        let unread = inbox.visibleUnread
        if onlyUnread { return unread.sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) } }
        let unreadIDs = Set(unread.compactMap(\.id))
        return (unread + inbox.history.filter { item in
            guard let id = item.id else { return true }
            return !unreadIDs.contains(id)
        }).sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
    }

    var body: some View {
        VStack(spacing: 0) {
            PTHeader(caption: "Inbox", title: "Notifications", onBack: { dismiss() })
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    controls
                    if !inbox.errorMessage.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(inbox.errorMessage).foregroundStyle(PT.danger)
                            Button("Retry") { inbox.retry() }
                                .frame(minHeight: 44)
                        }
                        .font(.subheadline)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .ptCard(radius: 16)
                    }
                    if inbox.isLoading && visibleItems.isEmpty {
                        ProgressView("Loading notifications")
                            .frame(maxWidth: .infinity)
                            .padding(32)
                    } else if visibleItems.isEmpty && inbox.errorMessage.isEmpty {
                        ContentUnavailableView(
                            onlyUnread ? "You’re caught up" : "No notifications yet",
                            systemImage: "bell.slash",
                            description: Text(onlyUnread ? "Read alerts are in All." : "New alerts will appear here.")
                        )
                    } else {
                        ForEach(visibleItems) { item in
                            if item.chatId != nil || !item.isRead {
                                Button {
                                    inbox.open(item)
                                    if item.chatId != nil { dismiss() }
                                } label: {
                                    row(item)
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint(item.chatId == nil ? "Marks as read" : "Opens the conversation")
                            } else {
                                row(item)
                            }
                        }
                    }
                }
                .padding(20)
            }
        }
        .background { PTBackground() }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Show notifications", selection: $onlyUnread) {
                Text("All").tag(false)
                Text("Unread").tag(true)
            }
            .pickerStyle(.segmented)
            HStack {
                Text("\(inbox.unreadNotifications) unread")
                    .font(.subheadline)
                    .foregroundStyle(ChatPalette.muted)
                Spacer()
                Button {
                    Task { await inbox.markAllRead() }
                } label: {
                    if inbox.markingAllRead {
                        ProgressView().accessibilityLabel("Marking all as read")
                    } else {
                        Label("Mark all read", systemImage: "checkmark.circle")
                    }
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
                .disabled(inbox.unreadNotifications == 0 || inbox.markingAllRead)
            }
        }
    }

    private func row(_ item: NotificationItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            PTIconTile(systemName: item.category.style.icon, tint: item.category.style.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(PT.text)
                Text(item.body).font(.subheadline).foregroundStyle(ChatPalette.muted)
                if let date = item.createdAt {
                    Text(date.shortTimeAgo).font(.caption).foregroundStyle(ChatPalette.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !item.isRead {
                Circle()
                    .fill(PT.highlight)
                    .frame(width: 8, height: 8)
                    .padding(.top, 6)
                    .accessibilityLabel("Unread")
            }
            if item.chatId != nil {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(ChatPalette.muted)
                    .padding(.top, 4)
                    .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(14)
        .frame(minHeight: 44)
        .ptCard(radius: 16)
        .contentShape(Rectangle())
    }
}
