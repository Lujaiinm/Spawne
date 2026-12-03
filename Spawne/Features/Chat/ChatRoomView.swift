import SwiftUI

struct ChatRoomView: View {
    @Binding var thread: ChatThread
    @Environment(\.dismiss) private var dismiss
    @State private var draft: String = ""
    @State private var isTyping: Bool = false
    @FocusState private var inputFocused: Bool

    private let cannedReplies: [String] = [
        "Haha nice, I'm in!",
        "Let's goooo",
        "Give me 5 minutes and I'll jump on",
        "Sounds like a plan",
        "Send me the lobby code"
    ]

    var body: some View {
        ZStack {
            ChatPalette.background.ignoresSafeArea()

            VStack(spacing: 0) {
                header
                Rectangle()
                    .fill(ChatPalette.border)
                    .frame(height: 1)
                messageList
                inputBar
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            thread.unread = 0
        }
    }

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

            if thread.isGroup {
                GroupAvatar(members: thread.members, size: 48)
            } else {
                ChatAvatar(name: thread.name, accent: thread.accent, presence: thread.presence, size: 48, ring: 3)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(thread.name)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white)
                Text(subtitleText)
                    .font(.system(size: 13))
                    .foregroundColor(subtitleColor)
            }

            Spacer()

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
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(ChatPalette.background)
    }

    private var subtitleText: String {
        if isTyping {
            return "typing..."
        } else if thread.isGroup {
            return "\(thread.members.count) members"
        } else {
            return thread.presence.label
        }
    }

    private var subtitleColor: Color {
        if isTyping {
            return ChatPalette.blue
        } else if thread.isGroup {
            return ChatPalette.muted
        } else {
            return thread.presence.color
        }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    ForEach(0..<thread.messages.count, id: \.self) { index in
                        bubble(thread.messages[index])
                    }
                    if isTyping {
                        typingBubble
                    }
                    Color.clear
                        .frame(height: 1)
                        .id("bottom")
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
            .onAppear {
                proxy.scrollTo("bottom", anchor: .bottom)
            }
            .onChange(of: thread.messages.count) { _, _ in
                withAnimation(.easeOut(duration: 0.25)) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
            .onChange(of: isTyping) { _, _ in
                withAnimation(.easeOut(duration: 0.25)) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
        }
    }

    private func bubble(_ message: ChatMessage) -> some View {
        HStack {
            if message.isMine {
                Spacer(minLength: 60)
            }
            VStack(alignment: message.isMine ? .trailing : .leading, spacing: 4) {
                if let senderName = message.sender {
                    if message.isMine == false {
                        Text(senderName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(ChatPalette.accentText)
                            .padding(.horizontal, 4)
                    }
                }
                Text(message.text)
                    .font(.system(size: 16))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(message.isMine ? ChatPalette.violet : ChatPalette.card)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                Text(message.time)
                    .font(.system(size: 11))
                    .foregroundColor(ChatPalette.muted)
                    .padding(.horizontal, 4)
            }
            if message.isMine == false {
                Spacer(minLength: 60)
            }
        }
    }

    private var typingBubble: some View {
        HStack {
            TypingDots()
                .padding(.horizontal, 16)
                .padding(.vertical, 15)
                .background(ChatPalette.card)
                .clipShape(RoundedRectangle(cornerRadius: 20))
            Spacer()
        }
    }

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
            .disabled(canSend == false)
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(ChatPalette.background)
    }

    private var canSend: Bool {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty == false
    }

    private func currentTime() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: Date())
    }

    private func send() {
        if canSend == false {
            return
        }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = ""
        thread.messages.append(ChatMessage(text: text, isMine: true, time: currentTime()))
        thread.lastMessage = "You: " + text
        thread.time = "now"
        simulateReply()
    }

    private func simulateReply() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            isTyping = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            isTyping = false
            let pick = Int.random(in: 0..<cannedReplies.count)
            let reply = cannedReplies[pick]
            var senderName: String? = nil
            if thread.isGroup {
                let memberPick = Int.random(in: 0..<thread.members.count)
                senderName = thread.members[memberPick].name
            }
            thread.messages.append(ChatMessage(text: reply, isMine: false, time: currentTime(), sender: senderName))
            if let name = senderName {
                thread.lastMessage = name + ": " + reply
            } else {
                thread.lastMessage = reply
            }
            thread.time = "now"
        }
    }
}

struct TypingDots: View {
    @State private var animate: Bool = false

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(ChatPalette.muted)
                    .frame(width: 8, height: 8)
                    .scaleEffect(animate ? 1.0 : 0.6)
                    .opacity(animate ? 1.0 : 0.4)
                    .animation(
                        .easeInOut(duration: 0.6)
                            .repeatForever(autoreverses: true)
                            .delay(Double(index) * 0.2),
                        value: animate
                    )
            }
        }
        .onAppear {
            animate = true
        }
    }
}

#Preview {
    NavigationStack {
        ChatRoomView(thread: .constant(ChatSampleData.threads[0]))
    }
    .preferredColorScheme(.dark)
}
