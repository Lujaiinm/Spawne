import SwiftUI
import FirebaseFirestore

enum ChatPalette {
    // Surfaces and accents follow the equipped reward theme (Sprint 4 global theme fix).
    static var background: Color { PT.bg }
    static var card: Color { PT.card }
    static var field: Color { PT.field }
    static let chip = Color(chatHex: 0x2A2B35)
    static let border = Color(chatHex: 0x23242E)
    static let divider = Color(chatHex: 0x1C1D26)
    static var violet: Color { PT.accent }
    static let accentText = Color(chatHex: 0x8B7BFF)
    static let blue = Color(chatHex: 0x5B9DFF)
    static var mint: Color { PT.highlight }
    static let muted = Color(chatHex: 0x8A8D9B)

    private static let friendAccents: [String: UInt32] = [
        "Zayed": 0x3F4A5C,
        "Maya": 0xB4673F,
        "Omar": 0x8C3B3B,
        "Sara": 0x9B5FC0,
        "Lina": 0x2F8F83
    ]

    static func accent(for name: String) -> Color {
        friendAccents[name].map { Color(chatHex: $0) } ?? violet
    }
}

extension Color {
    init(chatHex: UInt32) {
        let red = Double((chatHex >> 16) & 0xFF) / 255.0
        let green = Double((chatHex >> 8) & 0xFF) / 255.0
        let blue = Double(chatHex & 0xFF) / 255.0
        self.init(red: red, green: green, blue: blue)
    }
}

// Raw values match PlayerActivityStatus, so they can be read from users/{userId}.status
enum PresenceState: String {
    case online = "Online"
    case inGame = "In-Game"
    case away = "Away"
    case offline = "Offline"

    var color: Color {
        switch self {
        case .online:
            return ChatPalette.blue
        case .inGame:
            return ChatPalette.violet
        case .away:
            return .orange
        case .offline:
            return ChatPalette.muted
        }
    }

    var label: String {
        rawValue
    }
}

struct ChatMember: Identifiable {
    let id: String
    let name: String
    var handle: String = ""

    var accent: Color {
        ChatPalette.accent(for: name)
    }

    func matches(_ query: String) -> Bool {
        func normalized(_ value: String) -> String {
            value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
                .filter { $0.isLetter || $0.isNumber }
        }

        let term = normalized(query)
        return term.isEmpty || normalized(name).contains(term) || normalized(handle).contains(term)
    }
}

extension ChatThread {
    func members(excluding userId: String) -> [ChatMember] {
        otherMemberIds(for: userId).map { memberId in
            ChatMember(id: memberId, name: memberNames[memberId] ?? "Player")
        }
    }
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
    @Binding var requestedHandle: String?

    init(requestedHandle: Binding<String?> = .constant(nil)) {
        _requestedHandle = requestedHandle
    }

    // MARK: Firebase states

    @ObservedObject private var inbox = InboxStore.shared

    @State private var chats: [ChatThread] = []
    @State private var userId: String?
    @State private var chatListener: ListenerRegistration?
    @State private var isLoading = true
    @State private var errorMessage = ""
    @State private var composer: ChatComposerMode?
    @State private var selectedChat: ChatThread?
    @State private var showChat = false
    @State private var showNotifications = false
    @State private var directoryPlayers: [ChatMember] = []
    @State private var directoryLoading = false
    @State private var directoryError: String?
    @State private var openingPlayer = false

    // MARK: UI states

    @State private var query: String = ""

    private var searchTerm: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isSearching: Bool { !searchTerm.isEmpty }

    private var visibleChats: [ChatThread] {
        guard let userId, isSearching else { return chats }
        return chats.filter { $0.title(for: userId).localizedCaseInsensitiveContains(searchTerm) }
    }

    private var matchingPlayers: [ChatMember] {
        guard let userId else { return [] }
        let currentRecipients = Set(visibleChats.filter { !$0.isGroup }.flatMap { $0.otherMemberIds(for: userId) })
        return directoryPlayers.filter { !currentRecipients.contains($0.id) && $0.matches(searchTerm) }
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

                        if !errorMessage.isEmpty {
                            Text(errorMessage)
                                .font(.system(size: 14))
                                .foregroundColor(.red)
                            Button("Retry inbox") { Task { await retryInbox() } }
                                .foregroundColor(ChatPalette.accentText)
                        }
                        if !inbox.errorMessage.isEmpty {
                            Text(inbox.errorMessage).font(.footnote).foregroundStyle(ChatPalette.muted)
                            Button("Retry notifications") { inbox.retry() }
                                .font(.footnote)
                                .foregroundColor(ChatPalette.accentText)
                        }

                        if !isSearching || isLoading || !visibleChats.isEmpty {
                            recentSection
                        }
                        if isSearching {
                            playerSearchResults
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                    .padding(.bottom, 120)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showChat) {
                if let selectedChat, let userId {
                    ChatRoomView(chat: selectedChat, userId: userId)
                }
            }
            .navigationDestination(isPresented: $showNotifications) {
                NotificationsView()
            }
        }
        .sheet(item: $composer, onDismiss: {
            if selectedChat != nil { showChat = true }
        }) { mode in
            ChatComposerView(mode: mode) { chat in
                selectedChat = chat
                composer = nil
            }
        }
        .onChange(of: requestedHandle, initial: true) { _, handle in
            if let handle {
                openComposer(.direct(handle: handle))
                requestedHandle = nil
            }
        }
        .onChange(of: showChat) { _, presented in
            if !presented { selectedChat = nil }
        }
        .onChange(of: inbox.pendingChatId, initial: true) { _, chatId in
            if let chatId {
                inbox.pendingChatId = nil
                Task { await openChat(id: chatId) }
            }
        }
        .task {
            await loadInbox()
        }
        .task(id: isSearching) {
            if isSearching { await loadDirectory() }
        }
    }

    // MARK: Firebase - Load inbox

    private func loadInbox() async {
        if chatListener != nil, userId != nil {
            return
        }

        errorMessage = ""
        isLoading = chats.isEmpty

        do {
            let uid = try await AuthService.shared.signInIfNeeded()

            guard !Task.isCancelled else {
                return
            }

            userId = uid
            startListeners(userId: uid)

        } catch {
            errorMessage = error.friendlyDescription(action: "load messages")
            isLoading = false
        }
    }

    private func retryInbox() async {
        stopListeners()
        await loadInbox()
    }

    // MARK: Firebase - Real-time listeners

    private func startListeners(userId: String) {
        stopListeners()

        chatListener = ChatService.shared.listenToChats(userId: userId) { chats in
            self.chats = chats
            errorMessage = ""
            isLoading = false
        } onError: { error in
            errorMessage = error.friendlyDescription(action: "load messages")
            isLoading = false
            chatListener?.remove()
            chatListener = nil
        }
    }

    private func stopListeners() {
        chatListener?.remove()
        chatListener = nil
    }

    // MARK: Open a chat from a notification or toast

    private func openChat(id chatId: String) async {
        do {
            let uid = try await AuthService.shared.signInIfNeeded()
            let chat = try await ChatService.shared.fetchChat(chatId: chatId)

            if showNotifications || showChat {
                showNotifications = false
                showChat = false
                try? await Task.sleep(for: .milliseconds(400))
            }

            userId = uid
            selectedChat = chat
            showChat = true
        } catch {
            errorMessage = error.friendlyDescription(action: "open this chat")
        }
    }

    // MARK: Header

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
            Button { showNotifications = true } label: {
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
                    if inbox.unreadNotifications > 0 {
                        Text("\(inbox.unreadNotifications)")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.black)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(ChatPalette.blue)
                            .clipShape(Circle())
                            .offset(x: 4, y: -4)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Notifications, \(inbox.unreadNotifications) unread")
            .padding(.top, 6)
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 14) {
            actionButton(icon: "bubble.left", label: "New message") {
                openComposer(.direct(handle: ""))
            }
            actionButton(icon: "person.2", label: "Create group") {
                openComposer(.group)
            }
        }
    }

    private func openComposer(_ mode: ChatComposerMode) {
        selectedChat = nil
        inbox.toast = nil
        composer = mode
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
            TextField("", text: $query, prompt: Text("Search chats or players").foregroundColor(ChatPalette.muted))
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

    private var playerSearchResults: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Players")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white)

            if directoryLoading {
                ProgressView("Finding players")
            } else {
                ForEach(matchingPlayers) { player in
                    Button {
                        Task { await startDirectChat(with: player) }
                    } label: {
                        HStack(spacing: 12) {
                            ChatAvatar(name: player.name, accent: player.accent, presence: nil, size: 40)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(player.name).foregroundStyle(.white)
                                if !player.handle.isEmpty {
                                    Text(player.handle).font(.caption).foregroundStyle(ChatPalette.muted)
                                }
                            }
                            Spacer()
                            Image(systemName: "bubble.left").foregroundStyle(ChatPalette.accentText)
                        }
                        .padding(10)
                        .background(ChatPalette.card, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .disabled(openingPlayer)
                }
                if let directoryError {
                    Text(directoryError).font(.footnote).foregroundStyle(.red)
                    Button("Retry player search") { Task { await loadDirectory() } }
                } else if matchingPlayers.isEmpty, visibleChats.isEmpty {
                    Text("No chats or players match your search.")
                        .foregroundStyle(ChatPalette.muted)
                }
            }
        }
    }

    private func loadDirectory() async {
        directoryLoading = true
        directoryError = nil
        defer { directoryLoading = false }
        do {
            let uid = try await AuthService.shared.signInIfNeeded()
            let players = try await ChatService.shared.listPlayers(excluding: uid)
            if !Task.isCancelled { directoryPlayers = players }
        } catch {
            if !Task.isCancelled { directoryError = error.localizedDescription }
        }
    }

    private func startDirectChat(with player: ChatMember) async {
        guard !openingPlayer else { return }
        openingPlayer = true
        directoryError = nil
        defer { openingPlayer = false }
        do {
            let uid = try await AuthService.shared.signInIfNeeded()
            let chat = try await ChatService.shared.startChat(userId: uid, players: [player], groupName: nil)
            userId = uid
            selectedChat = chat
            showChat = true
        } catch {
            directoryError = "Unable to start chat: \(error.localizedDescription)"
        }
    }

    // MARK: Conversation list

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Recent")
                .font(.system(size: 26, weight: .bold))
                .foregroundColor(.white)
                .padding(.bottom, 14)

            if isLoading {
                ProgressView()
                    .tint(ChatPalette.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
            } else if let userId, !visibleChats.isEmpty {
                ForEach(visibleChats) { chat in
                    NavigationLink(destination: ChatRoomView(chat: chat, userId: userId)) {
                        threadRow(chat, userId: userId)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            } else {
                VStack(spacing: 10) {
                    Button {
                        openComposer(.direct(handle: ""))
                    } label: {
                        Image(systemName: "bubble.left.and.bubble.right")
                            .font(.system(size: 36))
                            .foregroundStyle(ChatPalette.accentText)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Start a message")
                    Text(isSearching ? "No conversations found" : "No conversations yet. Tap the bubble to start one.")
                        .font(.system(size: 15))
                        .multilineTextAlignment(.center)
                        .foregroundColor(ChatPalette.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
            }
        }
        .padding(.top, 10)
    }

    private func threadRow(_ chat: ChatThread, userId: String) -> some View {
        let title = chat.title(for: userId)
        let unread = chat.unreadCount(for: userId)

        return VStack(spacing: 0) {
            HStack(spacing: 16) {
                if chat.isGroup {
                    GroupAvatar(members: chat.members(excluding: userId), size: 64)
                } else {
                    ChatAvatar(name: title, accent: ChatPalette.accent(for: title), presence: nil, size: 64, ring: 4)
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(title)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundColor(.white)
                        Spacer()
                        Text(chat.lastMessageAt?.shortTimeAgo ?? "")
                            .font(.system(size: 14))
                            .foregroundColor(ChatPalette.muted)
                    }
                    Text(chat.preview(for: userId))
                        .font(.system(size: 16, weight: unread > 0 ? .semibold : .regular))
                        .foregroundColor(unread > 0 ? Color.white.opacity(0.85) : ChatPalette.muted)
                        .lineLimit(1)
                }

                if unread > 0 {
                    Text("\(unread)")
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
