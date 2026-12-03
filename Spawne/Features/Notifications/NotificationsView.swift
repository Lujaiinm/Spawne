import SwiftUI

enum NotificationCategory {
    case friends
    case games
    case rewards

    var style: ToastStyle {
        if self == .friends {
            return .message
        } else if self == .games {
            return .invite
        } else {
            return .reward
        }
    }
}

struct NotificationItem: Identifiable {
    let id = UUID()
    var category: NotificationCategory
    var title: String
    var body: String
    var time: String
    var isRead: Bool
}

enum NotificationSampleData {
    static let items: [NotificationItem] = [
        NotificationItem(category: .friends, title: "Maya sent you a message", body: "Lobby is open, join us", time: "2m", isRead: false),
        NotificationItem(category: .games, title: "Tournament starts soon", body: "Spawne Weekly Championship begins Sat 8:00 PM. Check in now.", time: "15m", isRead: false),
        NotificationItem(category: .friends, title: "Lina sent a friend request", body: "Accept to start playing together.", time: "1h", isRead: false),
        NotificationItem(category: .rewards, title: "Streak extended", body: "You're on a 12-day streak. Claim today's reward.", time: "3h", isRead: true),
        NotificationItem(category: .games, title: "Majlis table invite", body: "Sara invited you to join the Majlis party room.", time: "5h", isRead: true),
        NotificationItem(category: .rewards, title: "Level up!", body: "You reached level 14 and unlocked a new badge.", time: "1d", isRead: true)
    ]
}

enum NotificationFilter: String, CaseIterable {
    case all = "All"
    case unread = "Unread"
    case friends = "Friends"
    case games = "Games"
}

struct NotificationsView: View {
    @Binding var items: [NotificationItem]
    var showsBackButton: Bool = true

    @Environment(\.dismiss) private var dismiss
    @State private var filter: NotificationFilter = .all
    @State private var toast: ToastData? = nil

    private var visibleIndices: [Int] {
        var result: [Int] = []
        for i in 0..<items.count {
            let item = items[i]
            var matches = true
            if filter == .unread {
                matches = item.isRead == false
            } else if filter == .friends {
                matches = item.category == .friends
            } else if filter == .games {
                matches = item.category == .games
            }
            if matches {
                result.append(i)
            }
        }
        return result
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
                    notificationList
                    toastPreviewCard
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 120)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toast($toast)
    }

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
                ForEach(0..<NotificationFilter.allCases.count, id: \.self) { index in
                    let option = NotificationFilter.allCases[index]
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

    private var notificationList: some View {
        VStack(spacing: 0) {
            let indices = visibleIndices
            if indices.isEmpty {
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
                ForEach(0..<indices.count, id: \.self) { position in
                    let index = indices[position]
                    Button(action: {
                        items[index].isRead = true
                    }) {
                        notificationRow(items[index])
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
                        Text(item.time)
                            .font(.system(size: 14))
                            .foregroundColor(ChatPalette.muted)
                    }
                    Text(item.body)
                        .font(.system(size: 15))
                        .foregroundColor(ChatPalette.muted)
                        .multilineTextAlignment(.leading)
                }

                if item.isRead == false {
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

    private func markAllRead() {
        for i in 0..<items.count {
            items[i].isRead = true
        }
    }
}

#Preview {
    NavigationStack {
        NotificationsView(items: .constant(NotificationSampleData.items))
    }
    .preferredColorScheme(.dark)
}
