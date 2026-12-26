import SwiftUI

struct ChatRoomView: View {
    let chat: ChatThread
    let userId: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var inbox = InboxStore.shared

    // MARK: Firebase states

    @State private var messages: [ChatMessage] = []
    @State private var isLoadingMessages = true
    @State private var lastMarkedMessageId: String?
    @State private var showInvite = false
    @State private var inviteError: String?
    @State private var showMembers = false
    @State private var activity: PlayerActivityStatus?
    @State private var activityMessage = ""
    @State private var reloadID = UUID()
    @State private var loadError: String?
    @State private var errorMessage = ""
    @State private var isSending = false

    // MARK: UI states

    @State private var draft: String = ""
    @FocusState private var inputFocused: Bool
    @State private var typingEvents: [String: Date] = [:]
    @State private var typingNames: [String] = []
    @State private var typingIdleTask: Task<Void, Never>?
    @State private var lastTypingPublish: ContinuousClock.Instant?

    private static let inviteText = "🎮 Want to squad up? Let's play!"

    private var title: String {
        chat.title(for: userId)
    }

    private var peerID: String? {
        chat.isGroup ? nil : chat.otherMemberIds(for: userId).first
    }

    var body: some View {
        ZStack {
            PTBackground()

            VStack(spacing: 0) {
                header
                Rectangle()
                    .fill(ChatPalette.border)
                    .frame(height: 1)
                messageList

                if let loadError {
                    HStack(spacing: 12) {
                        Text(loadError).foregroundStyle(PT.danger)
                        Spacer()
                        Button("Retry") { reloadID = UUID() }.frame(minHeight: 44)
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 20)
                }
                if !errorMessage.isEmpty {
                    Text(errorMessage)
                        .font(.subheadline)
                        .foregroundStyle(PT.danger)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                }

                if draft.utf8.count > 4000 {
                    Text("This message is too long. Shorten it before sending.")
                        .font(.footnote)
                        .foregroundStyle(PT.danger)
                        .padding(.horizontal, 20)
                }
                if !typingNames.isEmpty {
                    Text(typingLabel)
                        .font(.subheadline)
                        .foregroundStyle(ChatPalette.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lineLimit(1)
                        .padding(.horizontal, 20)
                        .padding(.top, 4)
                }
                inputBar
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .sheet(isPresented: $showInvite) {
            inviteSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .interactiveDismissDisabled(isSending)
        }
        .sheet(isPresented: $showMembers) {
            NavigationStack {
                List(chat.memberIds, id: \.self) { id in
                    HStack {
                        Text(id == userId ? "You" : chat.memberNames[id] ?? "Player")
                        Spacer()
                        if id != userId { ChatActivityLabel(userID: id) }
                    }
                }
                .navigationTitle("Group members")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showMembers = false }
                    }
                }
            }
        }
        .task(id: reloadID) { await watchMessages() }
        .task(id: chat.id) {
            guard let chatID = chat.id else { return }
            for await events in ChatService.shared.typingEvents(in: chatID) {
                typingEvents = events
            }
            typingEvents = [:]
        }
        .task(id: typingEvents) { await displayActiveTypers() }
        .onChange(of: inputFocused) { _, focused in
            if !focused { stopTyping() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { stopTyping() }
        }
        .onDisappear { stopTyping() }
        .task(id: peerID) {
            activity = nil
            activityMessage = ""
            if let peerID {
                while !Task.isCancelled {
                    let latest = await ChatService.shared.sharedActivity(for: peerID)
                    guard !Task.isCancelled else { return }
                    activity = latest?.effectiveStatus
                    activityMessage = latest?.effectiveMessage ?? ""
                    try? await Task.sleep(for: .seconds(10))
                }
            }
        }
    }

    private var typingLabel: String {
        if let name = typingNames.first, typingNames.count == 1 {
            return "\(name) is typing…"
        }
        if typingNames.count == 2 {
            return "\(typingNames[0]) and \(typingNames[1]) are typing…"
        }
        return "\(typingNames.count) people are typing…"
    }

    private func displayActiveTypers() async {
        let members = chat.otherMemberIds(for: userId)
        while !Task.isCancelled {
            let now = Date()
            let active = members.filter { (typingEvents[$0] ?? .distantPast) > now }
            typingNames = active.map { chat.memberNames[$0] ?? "Player" }
            guard let expiry = active.compactMap({ typingEvents[$0] }).min() else { return }
            do {
                try await Task.sleep(for: .seconds(max(0, expiry.timeIntervalSinceNow)))
            } catch {
                return
            }
        }
    }

    private var typingDraft: Binding<String> {
        Binding(get: { draft }, set: { text in
            draft = text
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                stopTyping()
            } else {
                publishTyping()
            }
        })
    }

    private func publishTyping() {
        guard let chatID = chat.id, scenePhase == .active else { return }
        let now = ContinuousClock.now
        if lastTypingPublish.map({ $0.duration(to: now) >= .seconds(2) }) ?? true {
            ChatService.shared.setTyping(in: chatID, userID: userId, active: true)
            lastTypingPublish = now
        }
        typingIdleTask?.cancel()
        typingIdleTask = Task {
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            stopTyping()
        }
    }

    private func stopTyping() {
        typingIdleTask?.cancel()
        typingIdleTask = nil
        guard lastTypingPublish != nil, let chatID = chat.id else { return }
        lastTypingPublish = nil
        ChatService.shared.setTyping(in: chatID, userID: userId, active: false)
    }

    private func watchMessages() async {
        guard let chatId = chat.id else { return }
        inbox.activeChatId = chatId
        defer { if inbox.activeChatId == chatId { inbox.activeChatId = nil } }
        isLoadingMessages = messages.isEmpty
        loadError = nil
        var needsInitialRead = true
        for await result in ChatService.shared.messages(in: chatId) {
            guard !Task.isCancelled, AuthService.shared.currentUserId == userId else { return }
            isLoadingMessages = false
            switch result {
            case .success(let latest):
                messages = latest
                let incoming = latest.last(where: { $0.senderId != userId })?.id
                if needsInitialRead || incoming != lastMarkedMessageId {
                    needsInitialRead = false
                    lastMarkedMessageId = incoming
                    await markAsRead()
                }
            case .failure(let error):
                loadError = error.friendlyDescription(action: "load messages")
            }
        }
    }

    private func markAsRead() async {
        guard let chatId = chat.id, AuthService.shared.currentUserId == userId else { return }

        do {
            try await ChatService.shared.markAsRead(chatId: chatId, userId: userId)
            try await NotificationService.shared.markChatNotificationsAsRead(chatId: chatId, userId: userId)
        } catch {
            errorMessage = error.friendlyDescription(action: "update this chat")
        }
    }

    // MARK: Firebase - Send message

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSend else { return }
        stopTyping()
        draft = ""
        submit(text)
    }

    private func sendInvite() {
        guard !isSending, chat.id != nil, AuthService.shared.currentUserId == userId else { return }
        isSending = true
        inviteError = nil
        Task {
            defer { isSending = false }
            do {
                try await ChatService.shared.sendMessage(Self.inviteText, in: chat, from: userId)
                showInvite = false
            } catch {
                inviteError = error.friendlyDescription(action: "send this invite")
            }
        }
    }

    private var inviteSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    PTIconTile(systemName: "gamecontroller", tint: PT.highlight)
                    Spacer()
                    Button("Cancel") { showInvite = false }
                        .frame(minHeight: 44)
                        .disabled(isSending)
                }
                Text("Invite to play")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text("To: \(title)")
                    .font(.subheadline)
                    .foregroundStyle(ChatPalette.muted)
                Text(Self.inviteText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .ptCard(radius: 16)
                if let inviteError {
                    Text(inviteError).font(.subheadline).foregroundStyle(PT.danger)
                }
                PTPrimaryButton(title: isSending ? "Sending…" : "Send invite") { sendInvite() }
                    .disabled(isSending)
            }
            .padding(24)
        }
        .background { PTBackground() }
    }

    private func presentInvite() {
        inputFocused = false
        inviteError = nil
        showInvite = true
    }

    private func submit(_ text: String) {
        guard !isSending, chat.id != nil, AuthService.shared.currentUserId == userId else { return }
        isSending = true
        errorMessage = ""
        Task {
            defer { isSending = false }
            do {
                try await ChatService.shared.sendMessage(text, in: chat, from: userId)
            } catch {
                if draft.isEmpty { draft = text }
                errorMessage = error.friendlyDescription(action: "send this message")
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: {
                dismiss()
            }) {
                Circle()
                    .fill(ChatPalette.card)
                    .frame(width: 44, height: 44)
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

            if chat.isGroup {
                GroupAvatar(members: chat.members(excluding: userId), size: 48)
            } else {
                ChatAvatar(name: title, accent: ChatPalette.accent(for: title), presence: activity, size: 48, ring: 3)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .lineLimit(1)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white)
                if chat.isGroup {
                    Button("\(chat.memberIds.count) members") { showMembers = true }
                        .font(.subheadline)
                        .foregroundStyle(PT.highlight)
                        .frame(minHeight: 44, alignment: .topLeading)
                        .accessibilityHint("Shows the group member list")
                } else if let activity {
                    Text(activity.rawValue)
                        .font(.subheadline)
                        .foregroundStyle(activity.color)
                    if !activityMessage.isEmpty {
                        Text(activityMessage).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }

            Spacer()

            Button(action: presentInvite) {
                Image(systemName: "gamecontroller")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(PT.highlight)
                    .frame(width: 44, height: 44)
                    .background(PT.card, in: Circle())
                    .overlay(Circle().strokeBorder(PT.stroke))
            }
            .buttonStyle(.plain)
            .disabled(isSending || chat.id == nil)
            .accessibilityLabel("Invite to play")

        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(ChatPalette.background)
    }

    // MARK: Messages

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    if isLoadingMessages {
                        ProgressView()
                            .tint(ChatPalette.muted)
                            .padding(.top, 40)
                    } else if messages.isEmpty && errorMessage.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "bubble.left.and.bubble.right")
                                .font(.system(size: 36))
                                .foregroundColor(ChatPalette.muted)
                            Text("No messages yet")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(.white)
                            Text("Say hi to \(title)")
                                .font(.system(size: 15))
                                .foregroundColor(ChatPalette.muted)
                        }
                        .padding(.top, 60)
                    }
                    ForEach(messages) { message in
                        bubble(message)
                    }
                    Color.clear
                        .frame(height: 1)
                        .id("bottom")
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
            .onChange(of: messages.count) { _, _ in
                withAnimation(.easeOut(duration: 0.25)) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
        }
    }

    private func bubble(_ message: ChatMessage) -> some View {
        let isMine = message.senderId == userId

        return HStack {
            if isMine {
                Spacer(minLength: 60)
            }
            VStack(alignment: isMine ? .trailing : .leading, spacing: 4) {
                if chat.isGroup && !isMine {
                    Text(message.senderName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(ChatPalette.accentText)
                        .padding(.horizontal, 4)
                }
                if message.text == Self.inviteText {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Play invite", systemImage: "gamecontroller")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(PT.highlight)
                        Text(message.text).font(.subheadline).foregroundStyle(.white)
                    }
                    .padding(14)
                    .ptCard(radius: 16)
                } else {
                    Text(message.text)
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .background(isMine ? ChatPalette.violet : ChatPalette.card)
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                }
                Text(message.sentAt?.formatted(date: .omitted, time: .shortened) ?? "")
                    .font(.system(size: 11))
                    .foregroundColor(ChatPalette.muted)
                    .padding(.horizontal, 4)
            }
            if !isMine {
                Spacer(minLength: 60)
            }
        }
    }

    // MARK: Input

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField("", text: typingDraft, prompt: Text("Message...").foregroundColor(ChatPalette.muted))
                .foregroundColor(.white)
                .focused($inputFocused)
                .submitLabel(.send)
                .onSubmit {
                    send()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(ChatPalette.field)
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(ChatPalette.border, lineWidth: 1)
                )

            Button(action: {
                send()
            }) {
                ZStack {
                    Circle().fill(canSend ? ChatPalette.blue : ChatPalette.chip)
                    if isSending {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(canSend ? Color.black : ChatPalette.muted)
                    }
                }
                .frame(width: 44, height: 44)
            }
            .disabled(!canSend)
            .accessibilityLabel("Send")
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(ChatPalette.background)
    }

    private var canSend: Bool {
        !isSending && chat.id != nil &&
            !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            draft.utf8.count <= 4000
    }
}

private struct ChatActivityLabel: View {
    let userID: String
    @State private var activity: PlayerActivityStatus?
    @State private var activityMessage = ""

    var body: some View {
        Group {
            if let activity {
                VStack(alignment: .leading) {
                    Text(activity.rawValue).font(.subheadline).foregroundStyle(activity.color)
                    if !activityMessage.isEmpty {
                        Text(activityMessage).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
            .task(id: userID) {
                activity = nil
                activityMessage = ""
                while !Task.isCancelled {
                    let latest = await ChatService.shared.sharedActivity(for: userID)
                    guard !Task.isCancelled else { return }
                    activity = latest?.effectiveStatus
                    activityMessage = latest?.effectiveMessage ?? ""
                    try? await Task.sleep(for: .seconds(10))
                }
            }
    }
}

#Preview {
    NavigationStack {
        ChatRoomView(
            chat: ChatThread(
                name: "Squad Zero",
                isGroup: true,
                memberIds: ["me", "zayed", "maya"],
                memberNames: ["me": "Nova", "zayed": "Zayed", "maya": "Maya"],
                lastMessage: "",
                lastSenderId: "",
                lastSenderName: "",
                unreadCounts: [:]
            ),
            userId: "me"
        )
    }
    .preferredColorScheme(.dark)
}
