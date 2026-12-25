import SwiftUI

struct ChatRoomView: View {
    let chat: ChatThread
    let userId: String

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var inbox = InboxStore.shared

    // MARK: Firebase states

    @State private var messages: [ChatMessage] = []
    @State private var isLoadingMessages = true
    @State private var lastMarkedMessageId: String?
    @State private var showInviteConfirm = false
    @State private var showMembers = false
    @State private var activity: PlayerActivityStatus?
    @State private var reloadID = UUID()
    @State private var loadError: String?
    @State private var errorMessage = ""
    @State private var isSending = false

    // MARK: UI states

    @State private var draft: String = ""
    @FocusState private var inputFocused: Bool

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
                inputBar
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .confirmationDialog("Invite \(title) to play?", isPresented: $showInviteConfirm, titleVisibility: .visible) {
            Button("Send invite message") {
                sendInvite()
            }
            Button("Cancel", role: .cancel) {}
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
        .task(id: peerID) {
            activity = nil
            if let peerID {
                for await latest in ChatService.shared.sharedActivity(for: peerID) {
                    activity = latest
                }
            }
        }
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
        draft = ""
        submit(text, restoreDraft: true)
    }

    private func sendInvite() {
        submit("🎮 Want to squad up? Let's play!", restoreDraft: false)
    }

    private func submit(_ text: String, restoreDraft: Bool) {
        guard !isSending, chat.id != nil, AuthService.shared.currentUserId == userId else { return }
        isSending = true
        errorMessage = ""
        Task {
            defer { isSending = false }
            do {
                try await ChatService.shared.sendMessage(text, in: chat, from: userId)
            } catch {
                if restoreDraft && draft.isEmpty { draft = text }
                errorMessage = error.friendlyDescription(action: restoreDraft ? "send this message" : "send this invite")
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
                } else {
                    Text(activity?.rawValue ?? "Status unavailable")
                        .font(.subheadline)
                        .foregroundStyle(activity?.color ?? ChatPalette.muted)
                }
            }

            Spacer()

            Menu {
                Button("Invite to play", systemImage: "gamecontroller") { showInviteConfirm = true }
                    .disabled(isSending)
                if chat.isGroup {
                    Button("Group members", systemImage: "person.2") { showMembers = true }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(PT.card, in: Circle())
            }
            .accessibilityLabel("Conversation actions")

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
                Text(message.text)
                    .font(.system(size: 16))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(isMine ? ChatPalette.violet : ChatPalette.card)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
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
            TextField("", text: $draft, prompt: Text("Message...").foregroundColor(ChatPalette.muted))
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

    var body: some View {
        Text(activity?.rawValue ?? "Status unavailable")
            .font(.subheadline)
            .foregroundStyle(activity?.color ?? ChatPalette.muted)
            .task(id: userID) {
                activity = nil
                for await latest in ChatService.shared.sharedActivity(for: userID) { activity = latest }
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
