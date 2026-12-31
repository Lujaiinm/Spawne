import SwiftUI

enum ChatPalette {
    // Surfaces and accents follow the equipped reward theme (Sprint 4 global theme fix).
    static var background: Color { PT.bg }
    static var card: Color { PT.card }
    static var field: Color { PT.field }
    static var chip: Color { PT.adaptive(Color(chatHex: 0x2A2B35), light: PT.field) }
    static var border: Color { PT.adaptive(Color(chatHex: 0x23242E), light: PT.stroke) }
    static var violet: Color { PT.accent }
    static var accentText: Color { PT.highlight }
    static let blue = Color(chatHex: 0x5B9DFF)
    static var muted: Color { PT.adaptive(Color(chatHex: 0xADB2C3), light: PT.textSecondary) }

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
    var presence: PlayerActivityStatus?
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
    @Binding var requestedChatID: String?

    // Sends a shared post ID back to ContentView.
    var onOpenPost: (String) -> Void = { _ in }

    init(
        requestedHandle: Binding<String?> = .constant(nil),
        requestedChatID: Binding<String?> = .constant(nil),
        onOpenPost: @escaping (String) -> Void = { _ in }
    ) {
        _requestedHandle = requestedHandle
        _requestedChatID = requestedChatID
        self.onOpenPost = onOpenPost
    }

    private enum Destination: Hashable {
        case notifications
        case conversation
    }

    // MARK: Firebase states

    @ObservedObject private var inbox = InboxStore.shared

    @State private var userId: String?
    @State private var errorMessage = ""
    @State private var composer: ChatComposerMode?
    @State private var selectedChat: ChatThread?
    @State private var path: [Destination] = []
    @State private var directoryPlayers: [ChatMember] = []
    @State private var directoryLoading = false
    @State private var directoryError: String?
    @State private var openingPlayer = false

    // MARK: UI states

    @State private var query: String = ""

    private var searchTerm: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isSearching: Bool {
        !searchTerm.isEmpty
    }

    private var visibleChats: [ChatThread] {
        guard let userId, isSearching else {
            return inbox.chats
        }

        return inbox.chats.filter {
            $0.title(for: userId).localizedCaseInsensitiveContains(searchTerm)
        }
    }

    private var matchingPlayers: [ChatMember] {
        guard let userId else { return [] }

        let currentRecipients = Set(
            visibleChats
                .filter { !$0.isGroup }
                .flatMap { $0.otherMemberIds(for: userId) }
        )

        return directoryPlayers.filter {
            !currentRecipients.contains($0.id) && $0.matches(searchTerm)
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                PTBackground()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        actionButtons
                        searchField

                        if !errorMessage.isEmpty {
                            Text(errorMessage)
                                .font(.system(size: 14))
                                .foregroundColor(.red)
                        }

                        if !inbox.chatError.isEmpty {
                            Text(inbox.chatError)
                                .font(.footnote)
                                .foregroundStyle(PT.danger)

                            Button("Retry inbox") {
                                inbox.retryChats()
                            }
                            .font(.footnote)
                        }

                        if !inbox.errorMessage.isEmpty {
                            Text(inbox.errorMessage)
                                .font(.footnote)
                                .foregroundStyle(ChatPalette.muted)

                            Button("Retry notifications") {
                                inbox.retry()
                            }
                            .font(.footnote)
                            .foregroundColor(ChatPalette.accentText)
                        }

                        if !isSearching || inbox.isLoadingChats || !visibleChats.isEmpty {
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
            .safeAreaInset(edge: .top, spacing: 0) {
                header
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Destination.self) { route in
                switch route {
                case .notifications:
                    NotificationsView()

                case .conversation:
                    if let selectedChat, let userId {
                        ChatRoomView(
                            chat: selectedChat,
                            userId: userId,
                            onOpenSharedPost: { postId in
                                onOpenPost(postId)
                            }
                        )
                        .id(selectedChat.id)
                    }
                }
            }
        }
        .sheet(item: $composer, onDismiss: {
            if selectedChat != nil {
                path = [.conversation]
            }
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
        .task(id: requestedChatID) {
            guard let chatId = requestedChatID else { return }

            await openChat(id: chatId)

            if !Task.isCancelled, requestedChatID == chatId {
                requestedChatID = nil
            }
        }
        .task {
            userId = try? await AuthService.shared.signInIfNeeded()
            inbox.start()
        }
        .task(id: isSearching) {
            if isSearching {
                await loadDirectory()
            }
        }
    }

    // MARK: Open a chat from a notification or toast

    private func openChat(id chatId: String) async {
        do {
            let uid = try await AuthService.shared.signInIfNeeded()
            let chat = try await ChatService.shared.fetchChat(chatId: chatId)

            guard !Task.isCancelled,
                  AuthService.shared.currentUserId == uid else {
                return
            }

            userId = uid
            showConversation(chat)

        } catch {
            errorMessage = error.friendlyDescription(
                action: "open this chat"
            )
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            Text("Messages")
                .font(.system(size: 26, weight: .bold))
                .accessibilityAddTraits(.isHeader)

            Spacer()

            Button {
                path.append(.notifications)
            } label: {
                InboxBell()
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(PT.bg)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(PT.stroke)
                .frame(height: 1)
        }
    }

    private func showConversation(_ chat: ChatThread) {
        selectedChat = chat

        if composer != nil {
            composer = nil
        } else {
            path = [.conversation]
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

    private func actionButton(
        icon: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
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

            TextField(
                "",
                text: $query,
                prompt: Text("Search chats or players")
                    .foregroundColor(ChatPalette.muted)
            )
            .font(.system(size: 17))
            .foregroundColor(PT.text)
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
                .foregroundStyle(PT.text)

            if directoryLoading {
                ProgressView("Finding players")

            } else {
                ForEach(matchingPlayers) { player in
                    Button {
                        Task {
                            await startDirectChat(with: player)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            ChatAvatar(
                                name: player.name,
                                accent: player.accent,
                                presence: nil,
                                size: 40
                            )

                            VStack(alignment: .leading, spacing: 3) {
                                Text(player.name)
                                    .foregroundStyle(PT.text)

                                if !player.handle.isEmpty {
                                    Text(player.handle)
                                        .font(.caption)
                                        .foregroundStyle(ChatPalette.muted)
                                }
                            }

                            Spacer()

                            Image(systemName: "bubble.left")
                                .foregroundStyle(ChatPalette.accentText)
                        }
                        .padding(10)
                        .background(
                            ChatPalette.card,
                            in: RoundedRectangle(cornerRadius: 14)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(openingPlayer)
                }

                if let directoryError {
                    Text(directoryError)
                        .font(.footnote)
                        .foregroundStyle(.red)

                    Button("Retry player search") {
                        Task {
                            await loadDirectory()
                        }
                    }

                } else if matchingPlayers.isEmpty && visibleChats.isEmpty {
                    Text("No chats or players match your search.")
                        .foregroundStyle(ChatPalette.muted)
                }
            }
        }
    }

    private func loadDirectory() async {
        directoryLoading = true
        directoryError = nil

        defer {
            directoryLoading = false
        }

        do {
            let uid = try await AuthService.shared.signInIfNeeded()
            let players = try await ChatService.shared.listPlayers(
                excluding: uid
            )

            if !Task.isCancelled {
                directoryPlayers = players
            }

        } catch {
            if !Task.isCancelled {
                directoryError = error.localizedDescription
            }
        }
    }

    private func startDirectChat(with player: ChatMember) async {
        guard !openingPlayer else { return }

        openingPlayer = true
        directoryError = nil

        defer {
            openingPlayer = false
        }

        do {
            let uid = try await AuthService.shared.signInIfNeeded()

            let chat = try await ChatService.shared.startChat(
                userId: uid,
                players: [player],
                groupName: nil
            )

            userId = uid
            showConversation(chat)

        } catch {
            directoryError = "Unable to start chat: \(error.localizedDescription)"
        }
    }

    // MARK: Conversation list

    private var recentSection: some View {
        LazyVStack(alignment: .leading, spacing: 8) {
            Text("Recent")
                .font(.system(size: 26, weight: .bold))
                .foregroundColor(PT.text)
                .padding(.bottom, 14)

            if inbox.isLoadingChats {
                ProgressView()
                    .tint(ChatPalette.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)

            } else if let userId, !visibleChats.isEmpty {
                ForEach(visibleChats) { chat in
                    Button {
                        showConversation(chat)
                    } label: {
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

                    Text(
                        isSearching
                            ? "No conversations found"
                            : "No conversations yet. Tap the bubble to start one."
                    )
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

    private func threadRow(
        _ chat: ChatThread,
        userId: String
    ) -> some View {
        let title = chat.title(for: userId)
        let unread = inbox.unreadCount(for: chat)

        return VStack(spacing: 0) {
            HStack(spacing: 16) {
                if chat.isGroup {
                    GroupAvatar(
                        members: chat.members(excluding: userId),
                        size: 44
                    )
                } else {
                    ChatAvatar(
                        name: title,
                        accent: ChatPalette.accent(for: title),
                        presence: nil,
                        size: 44,
                        ring: 3
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(title)
                            .lineLimit(1)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(PT.text)

                        Spacer()

                        Text(chat.lastMessageAt?.shortTimeAgo ?? "")
                            .font(.system(size: 14))
                            .foregroundColor(ChatPalette.muted)
                    }

                    Text(chat.preview(for: userId))
                        .font(
                            .system(
                                size: 16,
                                weight: unread > 0 ? .semibold : .regular
                            )
                        )
                        .foregroundColor(
                            unread > 0
                                ? PT.text.opacity(0.85)
                                : ChatPalette.muted
                        )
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
            .padding(14)
            .ptCard(radius: 16)
            .contentShape(Rectangle())
        }
    }
}

#Preview {
    MessagesView()
        .preferredColorScheme(.dark)
}
