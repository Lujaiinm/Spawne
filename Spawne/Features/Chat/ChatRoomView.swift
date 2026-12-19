import SwiftUI
import FirebaseFirestore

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
    @State private var presence: PresenceState = .offline
    @State private var listener: ListenerRegistration?
    @State private var errorMessage = ""

    // MARK: UI states

    @State private var draft: String = ""
    @FocusState private var inputFocused: Bool

    private var title: String {
        chat.title(for: userId)
    }

    var body: some View {
        ZStack {
            ChatPalette.background.ignoresSafeArea()

            VStack(spacing: 0) {
                header
                Rectangle()
                    .fill(ChatPalette.border)
                    .frame(height: 1)
                messageList

                if !errorMessage.isEmpty {
                    HStack(spacing: 12) {
                        Text(errorMessage)
                            .font(.system(size: 13))
                            .foregroundColor(.red)
                        Spacer()
                        Button("Retry") {
                            Task { await openChat() }
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(ChatPalette.accentText)
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 6)
                }

                inputBar
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .confirmationDialog("Invite \(title) to play?", isPresented: $showInviteConfirm, titleVisibility: .visible) {
            Button("Send game invite") {
                sendInvite()
            }
            Button("Cancel", role: .cancel) {}
        }
        .task {
            await openChat()
        }
        .onAppear {
            inbox.activeChatId = chat.id
        }
        .onDisappear {
            if inbox.activeChatId == chat.id {
                inbox.activeChatId = nil
            }
            listener?.remove()
            listener = nil
            Task {
                await markAsRead()
            }
        }
    }

    // MARK: Firebase - Open chat

    private func openChat() async {
        guard let chatId = chat.id else {
            return
        }

        errorMessage = ""
        isLoadingMessages = true
        listener?.remove()
        listener = ChatService.shared.listenToMessages(chatId: chatId) { messages in
            self.messages = messages
            isLoadingMessages = false

            // Clears the unread badge while the chat is open, once per new incoming message
            if let last = messages.last, last.senderId != userId, last.id != lastMarkedMessageId {
                lastMarkedMessageId = last.id
                Task { await markAsRead() }
            }
        } onError: { error in
            errorMessage = error.friendlyDescription(action: "load messages")
            isLoadingMessages = false
        }

        await markAsRead()

        if !chat.isGroup, let friendId = chat.otherMemberIds(for: userId).first {
            presence = await ChatService.shared.fetchPresence(userId: friendId)
        }
    }

    private func markAsRead() async {
        guard let chatId = chat.id else {
            return
        }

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

        guard !text.isEmpty else {
            return
        }

        draft = ""
        errorMessage = ""

        // The listener shows the message right away, even before the server confirms it
        Task {
            do {
                try await ChatService.shared.sendMessage(text, in: chat, from: userId)
            } catch {
                draft = text
                errorMessage = error.friendlyDescription(action: "send this message")
            }
        }
    }

    private func sendInvite() {
        errorMessage = ""

        Task {
            do {
                try await ChatService.shared.sendMessage("🎮 Want to squad up? Let's play!", in: chat, from: userId)
            } catch {
                errorMessage = error.friendlyDescription(action: "send this invite")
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

            if chat.isGroup {
                GroupAvatar(members: chat.members(excluding: userId), size: 48)
            } else {
                ChatAvatar(name: title, accent: ChatPalette.accent(for: title), presence: presence, size: 48, ring: 3)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white)
                Text(chat.isGroup ? "\(chat.memberIds.count) members" : presence.label)
                    .font(.system(size: 13))
                    .foregroundColor(chat.isGroup ? ChatPalette.muted : presence.color)
            }

            Spacer()

            Button(action: {
                showInviteConfirm = true
            }) {
                Circle()
                    .fill(ChatPalette.card)
                    .frame(width: 40, height: 40)
                    .overlay(
                        Circle().stroke(ChatPalette.border, lineWidth: 1)
                    )
                    .overlay(
                        Image(systemName: "gamecontroller")
                            .font(.system(size: 16))
                            .foregroundColor(ChatPalette.accentText)
                    )
            }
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
            Circle()
                .fill(ChatPalette.card)
                .frame(width: 44, height: 44)
                .overlay(
                    Circle().stroke(ChatPalette.border, lineWidth: 1)
                )
                .overlay(
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                )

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
                Circle()
                    .fill(canSend ? ChatPalette.blue : ChatPalette.chip)
                    .frame(width: 44, height: 44)
                    .overlay(
                        Image(systemName: "arrow.up")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(canSend ? Color.black : ChatPalette.muted)
                    )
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
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
