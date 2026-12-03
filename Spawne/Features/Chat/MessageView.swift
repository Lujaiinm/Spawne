import SwiftUI

enum ChatPalette {
    static let background = Color(chatHex: 0x08090D)
    static let card = Color(chatHex: 0x13141B)
    static let field = Color(chatHex: 0x101118)
    static let chip = Color(chatHex: 0x2A2B35)
    static let border = Color(chatHex: 0x23242E)
    static let divider = Color(chatHex: 0x1C1D26)
    static let violet = Color(chatHex: 0x6C2BD9)
    static let accentText = Color(chatHex: 0x8B7BFF)
    static let blue = Color(chatHex: 0x5B9DFF)
    static let mint = Color(chatHex: 0x00F5D4)
    static let muted = Color(chatHex: 0x8A8D9B)
}

extension Color {
    init(chatHex: UInt32) {
        let red = Double((chatHex >> 16) & 0xFF) / 255.0
        let green = Double((chatHex >> 8) & 0xFF) / 255.0
        let blue = Double(chatHex & 0xFF) / 255.0
        self.init(red: red, green: green, blue: blue)
    }
}

enum PresenceState {
    case online
    case inGame
    case away
    case offline

    var color: Color {
        if self == .online {
            return ChatPalette.blue
        } else if self == .inGame {
            return ChatPalette.violet
        } else if self == .away {
            return Color.orange
        } else {
            return ChatPalette.muted
        }
    }

    var label: String {
        if self == .online {
            return "Online"
        } else if self == .inGame {
            return "In-Game"
        } else if self == .away {
            return "Away"
        } else {
            return "Offline"
        }
    }
}

struct ChatMember: Identifiable {
    let id = UUID()
    var name: String
    var accent: Color
}

struct ChatMessage: Identifiable {
    let id = UUID()
    var text: String
    var isMine: Bool
    var time: String
    var sender: String? = nil
}

struct ChatThread: Identifiable {
    let id = UUID()
    var name: String
    var lastMessage: String
    var time: String
    var unread: Int
    var presence: PresenceState
    var accent: Color
    var messages: [ChatMessage]
    var members: [ChatMember] = []

    var isGroup: Bool {
        return members.count > 0
    }
}

enum ChatSampleData {
    static let zayed = ChatMember(name: "Zayed", accent: Color(chatHex: 0x3F4A5C))
    static let maya = ChatMember(name: "Maya", accent: Color(chatHex: 0xB4673F))
    static let omar = ChatMember(name: "Omar", accent: Color(chatHex: 0x8C3B3B))
    static let sara = ChatMember(name: "Sara", accent: Color(chatHex: 0x9B5FC0))
    static let lina = ChatMember(name: "Lina", accent: Color(chatHex: 0x2F8F83))

    static let onlineFriends: [ChatMember] = [zayed, maya, omar, sara, lina]

    static let threads: [ChatThread] = [
        ChatThread(
            name: "Squad Zero",
            lastMessage: "Maya: Lobby is open, join us",
            time: "now",
            unread: 3,
            presence: .online,
            accent: ChatPalette.violet,
            messages: [
                ChatMessage(text: "Who's up for Warzone tonight?", isMine: false, time: "6:15 PM", sender: "Zayed"),
                ChatMessage(text: "Me, give me 10 minutes", isMine: true, time: "6:16 PM"),
                ChatMessage(text: "Count me in too", isMine: false, time: "6:18 PM", sender: "Omar"),
                ChatMessage(text: "Lobby is open, join us", isMine: false, time: "6:21 PM", sender: "Maya")
            ],
            members: [zayed, maya, omar]
        ),
        ChatThread(
            name: "Zayed",
            lastMessage: "That clutch was wild",
            time: "12m",
            unread: 1,
            presence: .online,
            accent: zayed.accent,
            messages: [
                ChatMessage(text: "GG last night", isMine: true, time: "5:40 PM"),
                ChatMessage(text: "That clutch was wild", isMine: false, time: "5:48 PM")
            ]
        ),
        ChatThread(
            name: "Maya",
            lastMessage: "Sent a clip",
            time: "1h",
            unread: 0,
            presence: .online,
            accent: maya.accent,
            messages: [
                ChatMessage(text: "Sent a clip", isMine: false, time: "4:50 PM")
            ]
        ),
        ChatThread(
            name: "Omar",
            lastMessage: "You: We can run it tomorrow",
            time: "3h",
            unread: 0,
            presence: .online,
            accent: omar.accent,
            messages: [
                ChatMessage(text: "Are we running the scrim today?", isMine: false, time: "2:30 PM"),
                ChatMessage(text: "We can run it tomorrow", isMine: true, time: "2:45 PM")
            ]
        ),
        ChatThread(
            name: "Tournament Team",
            lastMessage: "Sara: Check-in starts at 7:30",
            time: "1d",
            unread: 0,
            presence: .online,
            accent: ChatPalette.violet,
            messages: [
                ChatMessage(text: "Check-in starts at 7:30", isMine: false, time: "Yesterday", sender: "Sara")
            ],
            members: [sara, maya, omar]
        )
    ]
}

struct AvatarFace: View {
    var name: String
    var accent: Color
    var size: CGFloat

    var body: some View {
        if let photo = UIImage(named: name.lowercased()) {
            Image(uiImage: photo)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
        } else {
            Circle()
                .fill(accent)
                .frame(width: size, height: size)
                .overlay(
                    Text(String(name.prefix(1)).uppercased())
                        .font(.system(size: size * 0.4, weight: .bold))
                        .foregroundColor(.white)
                )
        }
    }
}

struct ChatAvatar: View {
    var name: String
    var accent: Color
    var presence: PresenceState?
    var size: CGFloat
    var ring: CGFloat = 0

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack {
                if ring > 0 {
                    Circle()
                        .fill(ChatPalette.chip)
                        .frame(width: size, height: size)
                }
                AvatarFace(name: name, accent: accent, size: size - ring * 2)
            }
            if let state = presence {
                Circle()
                    .fill(state.color)
                    .frame(width: size * 0.2, height: size * 0.2)
                    .overlay(
                        Circle().stroke(ChatPalette.background, lineWidth: 2.5)
                    )
                    .offset(x: -size * 0.02, y: -size * 0.06)
            }
        }
        .frame(width: size, height: size)
    }
}

struct GroupAvatar: View {
    var members: [ChatMember]
    var size: CGFloat

    var body: some View {
        let small = size * 0.62
        ZStack(alignment: .topLeading) {
            if members.count > 0 {
                memberCircle(members[0], small: small)
                    .offset(x: 0, y: size * 0.04)
            }
            if members.count > 1 {
                memberCircle(members[1], small: small)
                    .offset(x: size - small, y: 0)
            }
            if members.count > 2 {
                memberCircle(members[2], small: small)
                    .offset(x: (size - small) / 2, y: size - small)
            }
        }
        .frame(width: size, height: size, alignment: .topLeading)
    }

    private func memberCircle(_ member: ChatMember, small: CGFloat) -> some View {
        AvatarFace(name: member.name, accent: member.accent, size: small)
            .overlay(
                Circle().stroke(ChatPalette.background, lineWidth: 2.5)
            )
    }
}

struct MessagesView: View {
    @State private var threads: [ChatThread] = ChatSampleData.threads
    @State private var notifications: [NotificationItem] = NotificationSampleData.items
    @State private var query: String = ""
    @State private var toast: ToastData? = nil

    private var visibleIndices: [Int] {
        var result: [Int] = []
        for i in 0..<threads.count {
            var matchesQuery = true
            if query.isEmpty == false {
                matchesQuery = threads[i].name.lowercased().contains(query.lowercased())
            }
            if matchesQuery {
                result.append(i)
            }
        }
        return result
    }

    private var unreadNotificationCount: Int {
        var count = 0
        for i in 0..<notifications.count {
            if notifications[i].isRead == false {
                count += 1
            }
        }
        return count
    }

    var body: some View {
        NavigationStack {
            ZStack {
                ChatPalette.background.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        header
                        Rectangle()
                            .fill(ChatPalette.border)
                            .frame(height: 1)
                            .padding(.horizontal, -18)
                        actionButtons
                        searchField
                        onlineStrip
                        recentSection
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                    .padding(.bottom, 120)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .toast($toast)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("YOUR COMMS")
                    .font(.system(size: 13, weight: .semibold))
                    .tracking(2.5)
                    .foregroundColor(ChatPalette.muted)
                Text("Messages")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundColor(.white)
            }
            Spacer()
            NavigationLink(destination: NotificationsView(items: $notifications)) {
                ZStack(alignment: .topTrailing) {
                    Circle()
                        .fill(ChatPalette.card)
                        .frame(width: 44, height: 44)
                        .overlay(
                            Circle().stroke(ChatPalette.border, lineWidth: 1)
                        )
                        .overlay(
                            Image(systemName: "bell")
                                .font(.system(size: 18))
                                .foregroundColor(.white)
                        )
                    if unreadNotificationCount > 0 {
                        Text("\(unreadNotificationCount)")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.black)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(ChatPalette.blue)
                            .clipShape(Circle())
                            .offset(x: 4, y: -4)
                    }
                }
            }
            .padding(.top, 6)
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 14) {
            actionButton(icon: "bubble.left", label: "New message") {
                toast = ToastData(style: .success, title: "New message", message: "Pick a friend to start chatting")
            }
            actionButton(icon: "person.2", label: "Create group") {
                toast = ToastData(style: .success, title: "Create group", message: "Choose friends to add to your squad")
            }
        }
    }

    private func actionButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                Text(label)
                    .font(.system(size: 16, weight: .semibold))
            }
            .foregroundColor(ChatPalette.accentText)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(ChatPalette.card)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(ChatPalette.border, lineWidth: 1)
            )
        }
    }

    private var searchField: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18))
                .foregroundColor(ChatPalette.muted)
            TextField("", text: $query, prompt: Text("Search conversations").foregroundColor(ChatPalette.muted))
                .font(.system(size: 17))
                .foregroundColor(.white)
                .autocorrectionDisabled()
        }
        .padding(.horizontal, 18)
        .frame(height: 58)
        .background(ChatPalette.field)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(ChatPalette.border, lineWidth: 1)
        )
    }

    private var onlineStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(0..<ChatSampleData.onlineFriends.count, id: \.self) { index in
                    let friend = ChatSampleData.onlineFriends[index]
                    VStack(spacing: 8) {
                        ChatAvatar(name: friend.name, accent: friend.accent, presence: .online, size: 66, ring: 4)
                        Text(friend.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
            }
        }
        .padding(.top, 4)
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Recent")
                .font(.system(size: 26, weight: .bold))
                .foregroundColor(.white)
                .padding(.bottom, 14)

            let indices = visibleIndices
            if indices.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "bubble.left.and.bubble.right")
                        .font(.system(size: 36))
                        .foregroundColor(ChatPalette.muted)
                    Text("No conversations found")
                        .font(.system(size: 15))
                        .foregroundColor(ChatPalette.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
            } else {
                ForEach(0..<indices.count, id: \.self) { position in
                    let index = indices[position]
                    NavigationLink(destination: ChatRoomView(thread: $threads[index])) {
                        threadRow(threads[index])
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
        .padding(.top, 10)
    }

    private func threadRow(_ thread: ChatThread) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                if thread.isGroup {
                    GroupAvatar(members: thread.members, size: 64)
                } else {
                    ChatAvatar(name: thread.name, accent: thread.accent, presence: nil, size: 64, ring: 4)
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(thread.name)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundColor(.white)
                        Spacer()
                        Text(thread.time)
                            .font(.system(size: 14))
                            .foregroundColor(ChatPalette.muted)
                    }
                    Text(thread.lastMessage)
                        .font(.system(size: 16, weight: thread.unread > 0 ? .semibold : .regular))
                        .foregroundColor(thread.unread > 0 ? Color.white.opacity(0.85) : ChatPalette.muted)
                        .lineLimit(1)
                }

                if thread.unread > 0 {
                    Text("\(thread.unread)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.black)
                        .frame(width: 32, height: 32)
                        .background(ChatPalette.blue)
                        .clipShape(Circle())
                }
            }
            .padding(.vertical, 16)

            Rectangle()
                .fill(ChatPalette.divider)
                .frame(height: 1)
        }
    }
}

#Preview {
    MessagesView()
        .preferredColorScheme(.dark)
}
