import SwiftUI
import PhotosUI
import AVKit
import UniformTypeIdentifiers

struct ChatRoomView: View {
    let chat: ChatThread
    let userId: String
    var onOpenSharedPost: (String) -> Void = { _ in }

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
    @State private var activity: PlayerPresence?
    @State private var reloadID = UUID()
    @State private var loadError: String?
    @State private var errorMessage = ""
    @State private var isSending = false

    @State private var showMediaPicker = false
    @State private var showFiles = false
    @State private var selectedMedia: PhotosPickerItem?
    @State private var attachment: DraftAttachment?
    @State private var uploadedURL: String?
    @State private var isPreparingMedia = false
    @State private var showEmoji = false
    @State private var playbackURL: URL?
    @State private var player: AVPlayer?

    private let emojis = [
        "😀", "😂", "😍", "🥹", "😭", "😎", "🤔", "👏",
        "👍", "🙌", "❤️", "🔥", "🎮", "🏆", "🎉", "👋"
    ]

    private enum DraftAttachment {
        case image(UIImage)
        case video(URL)

        var type: ChatMediaType {
            if case .video = self { return .video }
            return .image
        }
    }

    // MARK: UI states

    @State private var draft: String = ""
    @FocusState private var inputFocused: Bool
    @State private var typingEvents: [String: Date] = [:]
    @State private var typingNames: [String] = []
    @State private var typingIdleTask: Task<Void, Never>?
    @State private var lastTypingPublish: ContinuousClock.Instant?

    private static let inviteText = ChatService.inviteText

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
                        Text(loadError)
                            .foregroundStyle(PT.danger)

                        Spacer()

                        Button("Retry") {
                            reloadID = UUID()
                        }
                        .frame(minHeight: 44)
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
                        let name = id == userId
                            ? "You"
                            : chat.memberNames[id] ?? "Player"

                        PublicPlayerProfileLink(playerID: id, name: name) {
                            Text(name)
                        }

                        Spacer()

                        if id != userId {
                            ChatActivityLabel(userID: id)
                        }
                    }
                }
                .navigationTitle("Group members")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            showMembers = false
                        }
                    }
                }
            }
        }

        .photosPicker(
            isPresented: $showMediaPicker,
            selection: $selectedMedia,
            matching: .any(of: [.images, .videos])
        )

        .fileImporter(
            isPresented: $showFiles,
            allowedContentTypes: [.image, .movie],
            allowsMultipleSelection: false
        ) { result in
            guard !isSending else { return }

            do {
                if let file = try result.get().first {
                    try prepareFile(file)
                }
            } catch {
                errorMessage = error.friendlyDescription(
                    action: "open this attachment"
                )
            }
        }

        .task(id: selectedMedia) {
            await preparePhotoSelection()
        }

        .sheet(
            isPresented: Binding(
                get: { playbackURL != nil },
                set: { if !$0 { playbackURL = nil } }
            )
        ) {
            if let playbackURL {
                VideoPlayer(player: player)
                    .task(id: playbackURL) {
                        player = AVPlayer(url: playbackURL)
                    }
                    .onDisappear {
                        player?.pause()
                        player = nil
                    }
            }
        }

        .task(id: reloadID) {
            await watchMessages()
        }

        .task(id: chat.id) {
            guard let chatID = chat.id else { return }

            for await events in ChatService.shared.typingEvents(in: chatID) {
                typingEvents = events
            }

            typingEvents = [:]
        }

        .task(id: typingEvents) {
            await displayActiveTypers()
        }

        .onChange(of: inputFocused) { _, focused in
            if !focused {
                stopTyping()
            }
        }

        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                stopTyping()
            }
        }

        .onDisappear {
            stopTyping()
        }

        .task(id: peerID) {
            activity = nil

            if let peerID {
                for await latest in ChatService.shared.sharedActivity(for: peerID) {
                    activity = latest
                }
            }
        }
    }

    // MARK: Typing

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

            let active = members.filter {
                (typingEvents[$0] ?? .distantPast) > now
            }

            typingNames = active.map {
                chat.memberNames[$0] ?? "Player"
            }

            guard let expiry = active.compactMap({
                typingEvents[$0]
            }).min() else {
                return
            }

            do {
                try await Task.sleep(
                    for: .seconds(max(0, expiry.timeIntervalSinceNow))
                )
            } catch {
                return
            }
        }
    }

    private var typingDraft: Binding<String> {
        Binding(
            get: { draft },
            set: { text in
                draft = text

                if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    stopTyping()
                } else {
                    publishTyping()
                }
            }
        )
    }

    private func publishTyping() {
        guard let chatID = chat.id, scenePhase == .active else {
            return
        }

        let now = ContinuousClock.now

        if lastTypingPublish.map({
            $0.duration(to: now) >= .seconds(2)
        }) ?? true {
            ChatService.shared.setTyping(
                in: chatID,
                userID: userId,
                active: true
            )

            lastTypingPublish = now
        }

        typingIdleTask?.cancel()

        typingIdleTask = Task {
            do {
                try await Task.sleep(for: .seconds(3))
            } catch {
                return
            }

            stopTyping()
        }
    }

    private func stopTyping() {
        typingIdleTask?.cancel()
        typingIdleTask = nil

        guard lastTypingPublish != nil, let chatID = chat.id else {
            return
        }

        lastTypingPublish = nil

        ChatService.shared.setTyping(
            in: chatID,
            userID: userId,
            active: false
        )
    }

    // MARK: Watch Messages

    private func watchMessages() async {
        guard let chatId = chat.id else { return }

        inbox.activeChatId = chatId

        defer {
            if inbox.activeChatId == chatId {
                inbox.activeChatId = nil
            }
        }

        isLoadingMessages = messages.isEmpty
        loadError = nil

        var needsInitialRead = true
        var pendingRead: Task<Void, Never>?

        defer {
            pendingRead?.cancel()
        }

        for await result in ChatService.shared.messages(in: chatId) {
            guard !Task.isCancelled,
                  AuthService.shared.currentUserId == userId else {
                return
            }

            isLoadingMessages = false

            switch result {
            case .success(let latest):
                messages = latest

                let incoming = latest.last(where: {
                    $0.senderId != userId
                })?.id

                if needsInitialRead || incoming != lastMarkedMessageId {
                    needsInitialRead = false
                    lastMarkedMessageId = incoming

                    pendingRead?.cancel()

                    pendingRead = Task {
                        do {
                            try await Task.sleep(for: .milliseconds(350))
                        } catch {
                            return
                        }

                        await markAsRead()
                    }
                }

            case .failure(let error):
                loadError = error.friendlyDescription(
                    action: "load messages"
                )
            }
        }
    }

    private func markAsRead() async {
        guard let chatId = chat.id,
              AuthService.shared.currentUserId == userId else {
            return
        }

        do {
            try await ChatService.shared.markAsRead(
                chatId: chatId,
                userId: userId
            )

            try await NotificationService.shared.markChatNotificationsAsRead(
                chatId: chatId,
                userId: userId
            )
        } catch {
            errorMessage = error.friendlyDescription(
                action: "update this chat"
            )
        }
    }

    // MARK: Firebase - Send Message

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)

        guard canSend else { return }

        stopTyping()
        submit(text)
    }

    private func replaceAttachment(_ next: DraftAttachment?) {
        if case let .video(url) = attachment {
            try? FileManager.default.removeItem(at: url)
        }

        attachment = next
        uploadedURL = nil
    }

    private func prepareFile(_ file: URL) throws {
        let hasAccess = file.startAccessingSecurityScopedResource()

        defer {
            if hasAccess {
                file.stopAccessingSecurityScopedResource()
            }
        }

        let values = try file.resourceValues(
            forKeys: [.fileSizeKey, .contentTypeKey]
        )

        if values.contentType?.conforms(to: .movie) == true {
            guard let size = values.fileSize,
                  size <= 100_000_000 else {
                throw UploadError.videoTooLarge
            }

            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(file.pathExtension)

            try FileManager.default.copyItem(at: file, to: copy)

            replaceAttachment(.video(copy))

        } else {
            guard let size = values.fileSize,
                  size <= 10_000_000 else {
                throw UploadError.imageTooLarge
            }

            guard let image = UIImage(
                data: try Data(contentsOf: file)
            ) else {
                throw UploadError.invalidImage
            }

            replaceAttachment(.image(image))
        }

        errorMessage = ""
    }

    private func preparePhotoSelection() async {
        guard let item = selectedMedia else { return }

        isPreparingMedia = true

        defer {
            isPreparingMedia = false
            selectedMedia = nil
        }

        do {
            if item.supportedContentTypes.contains(where: {
                $0.conforms(to: .movie)
            }) {
                guard let video = try await item.loadTransferable(
                    type: VideoTransferable.self
                ) else {
                    throw UploadError.invalidVideo
                }

                defer {
                    try? FileManager.default.removeItem(at: video.url)
                }

                try Task.checkCancellation()
                try prepareFile(video.url)

            } else {
                guard let data = try await item.loadTransferable(
                    type: Data.self
                ),
                let image = UIImage(data: data) else {
                    throw UploadError.invalidImage
                }

                try Task.checkCancellation()
                replaceAttachment(.image(image))
            }

            errorMessage = ""

        } catch is CancellationError {
        } catch {
            errorMessage = error.friendlyDescription(
                action: "open this attachment"
            )
        }
    }

    // MARK: Invite

    private func inviteCooldown(at date: Date) -> Int {
        guard let chatID = chat.id else { return 0 }

        return ChatService.shared.inviteCooldown(
            chatID: chatID,
            userID: userId,
            now: date
        )
    }

    private func sendInvite() {
        guard !isSending,
              inviteCooldown(at: .now) == 0,
              chat.id != nil,
              AuthService.shared.currentUserId == userId else {
            return
        }

        isSending = true
        inviteError = nil

        Task {
            defer {
                isSending = false
            }

            do {
                try await ChatService.shared.sendMessage(
                    Self.inviteText,
                    in: chat,
                    from: userId
                )

                showInvite = false

            } catch {
                inviteError = error.friendlyDescription(
                    action: "send this invite"
                )
            }
        }
    }

    private var inviteSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    PTIconTile(
                        systemName: "gamecontroller",
                        tint: PT.highlight
                    )

                    Spacer()

                    Button("Cancel") {
                        showInvite = false
                    }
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
                    Text(inviteError)
                        .font(.subheadline)
                        .foregroundStyle(PT.danger)
                }

                TimelineView(.periodic(from: .now, by: 1)) { tick in
                    let remaining = inviteCooldown(at: tick.date)

                    PTPrimaryButton(
                        title: isSending
                            ? "Sending…"
                            : remaining > 0
                                ? "Send again in \(remaining)s"
                                : "Send invite"
                    ) {
                        sendInvite()
                    }
                    .disabled(isSending || remaining > 0)
                    .opacity(remaining > 0 ? 0.45 : 1)
                }
            }
            .padding(24)
        }
        .background {
            PTBackground()
        }
    }

    private func presentInvite() {
        inputFocused = false
        inviteError = nil
        showInvite = true
    }

    private func submit(_ text: String) {
        guard !isSending,
              chat.id != nil,
              AuthService.shared.currentUserId == userId else {
            return
        }

        isSending = true
        errorMessage = ""

        Task {
            defer {
                isSending = false
            }

            do {
                if let attachment, uploadedURL == nil {
                    switch attachment {
                    case .image(let image):
                        uploadedURL = try await CloudinaryService.shared.uploadPostImage(image)

                    case .video(let file):
                        uploadedURL = try await CloudinaryService.shared.uploadPostVideo(from: file)
                    }
                }

                let body = attachment.map {
                    text.isEmpty ? $0.type.label : "\($0.type.label): \(text)"
                } ?? text

                try await ChatService.shared.sendMessage(
                    body,
                    in: chat,
                    from: userId,
                    mediaType: attachment?.type,
                    mediaURL: uploadedURL
                )

                draft = ""
                replaceAttachment(nil)

            } catch {
                errorMessage = error.friendlyDescription(
                    action: "send this message"
                )
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: {
                guard !isSending else { return }

                replaceAttachment(nil)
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
                            .foregroundColor(PT.text)
                    )
            }
            .accessibilityLabel("Back")

            if chat.isGroup {
                GroupAvatar(
                    members: chat.members(excluding: userId),
                    size: 48
                )
            } else {
                PublicPlayerProfileLink(playerID: peerID, name: title) {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        ChatAvatar(
                            name: title,
                            accent: ChatPalette.accent(for: title),
                            presence: activity?.displayStatus(at: context.date),
                            size: 48,
                            ring: 3
                        )
                    }
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                PublicPlayerProfileLink(playerID: peerID, name: title) {
                    Text(title)
                        .lineLimit(1)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(PT.text)
                }

                if chat.isGroup {
                    Button("\(chat.memberIds.count) members") {
                        showMembers = true
                    }
                    .font(.subheadline)
                    .foregroundStyle(PT.highlight)
                    .frame(minHeight: 44, alignment: .topLeading)
                    .accessibilityHint("Shows the group member list")

                } else if peerID != nil {
                    PresenceStatusText(presence: activity)
                }
            }

            Spacer()

            TimelineView(.periodic(from: .now, by: 1)) { tick in
                let remaining = inviteCooldown(at: tick.date)

                Button(action: presentInvite) {
                    Image(systemName: "gamecontroller")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(
                            remaining > 0 ? ChatPalette.muted : PT.highlight
                        )
                        .frame(width: 44, height: 44)
                        .background(PT.card, in: Circle())
                        .overlay(Circle().strokeBorder(PT.stroke))
                }
                .buttonStyle(.plain)
                .disabled(isSending || chat.id == nil || remaining > 0)
                .accessibilityLabel(
                    remaining > 0
                        ? "Invite available in \(remaining) seconds"
                        : "Invite to play"
                )
            }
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
                                .foregroundColor(PT.text)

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

            VStack(
                alignment: isMine ? .trailing : .leading,
                spacing: 4
            ) {
                if chat.isGroup && !isMine {
                    PublicPlayerProfileLink(
                        playerID: message.senderId,
                        name: message.senderName
                    ) {
                        Text(message.senderName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(ChatPalette.accentText)
                            .padding(.horizontal, 4)
                    }
                }

                // Shared post takes priority over normal message content.
                if let sharedPost = message.sharedPost {
                    sharedPostCard(sharedPost, comment: message.text)

                } else if let type = message.mediaType,
                          let url = type.deliveryURL(message.mediaURL) {

                    if type == .image {
                        AsyncImage(url: url) { phase in
                            if let image = phase.image {
                                image.resizable().scaledToFit()
                            } else if phase.error != nil {
                                Label(
                                    "Photo unavailable",
                                    systemImage: "photo"
                                )
                            } else {
                                ProgressView()
                            }
                        }
                        .frame(width: 200, height: 148)
                        .background(ChatPalette.card)
                        .clipShape(.rect(cornerRadius: 12))

                    } else {
                        Button {
                            playbackURL = url
                        } label: {
                            ChatVideoThumbnail(
                                url: url,
                                size: CGSize(width: 200, height: 148)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Play video")
                    }

                } else if message.mediaType == nil &&
                            message.text == Self.inviteText {

                    VStack(alignment: .leading, spacing: 8) {
                        Label(
                            "Play invite",
                            systemImage: "gamecontroller"
                        )
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PT.highlight)

                        Text(message.text)
                            .font(.subheadline)
                            .foregroundStyle(PT.text)
                    }
                    .padding(14)
                    .ptCard(radius: 16)

                } else if message.text != message.mediaType?.label {
                    Text(message.text)
                        .font(.system(size: 16))
                        .foregroundColor(isMine ? .white : PT.text)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .background(
                            isMine ? ChatPalette.violet : ChatPalette.card
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                }

                Text(
                    message.sentAt?.formatted(
                        date: .omitted,
                        time: .shortened
                    ) ?? ""
                )
                .font(.system(size: 11))
                .foregroundColor(ChatPalette.muted)
                .padding(.horizontal, 4)
            }

            if !isMine {
                Spacer(minLength: 60)
            }
        }
    }

    // MARK: Shared Post Card

        private func sharedPostCard(
            _ post: SharedPostPreview,
            comment: String
        ) -> some View {

            Button {
                onOpenSharedPost(post.postId)
            } label: {

                VStack(alignment: .leading, spacing: 10) {

                    HStack(spacing: 8) {
                        Image(systemName: "arrowshape.turn.up.right.fill")
                            .foregroundStyle(PT.highlight)

                        Text("Shared a post")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(PT.highlight)
                    }

                    // Optional sender comment
                    if !comment.isEmpty && comment != "Shared a post" {
                        Text(comment)
                            .font(.subheadline)
                            .foregroundStyle(PT.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(ChatPalette.field)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    if let mediaURL = post.mediaURL,
                       post.mediaType == "image",
                       let url = URL(string: mediaURL),
                       url.scheme == "https" {

                        AsyncImage(url: url) { phase in
                            if let image = phase.image {
                                image
                                    .resizable()
                                    .scaledToFill()
                            } else {
                                Rectangle()
                                    .fill(ChatPalette.field)
                                    .overlay {
                                        Image(systemName: "photo")
                                            .foregroundStyle(ChatPalette.muted)
                                    }
                            }
                        }
                        .frame(width: 230, height: 145)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                    } else if post.mediaType == "video" {
                        ZStack {
                            Rectangle()
                                .fill(ChatPalette.field)
                                .frame(width: 230, height: 100)

                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 38))
                                .foregroundStyle(.white)

                            Text("Video")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .offset(y: 35)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text(post.authorName)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(PT.text)

                        Text(post.game)
                            .font(.caption)
                            .foregroundStyle(PT.highlight)

                        if !post.content.isEmpty {
                            Text(post.content)
                                .font(.subheadline)
                                .foregroundStyle(PT.text)
                                .lineLimit(3)
                        }

                        HStack {
                            Spacer()

                            Text("View original post")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(PT.highlight)

                            Image(systemName: "arrow.up.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(PT.highlight)
                        }
                    }
                }
                .padding(12)
                .frame(width: 254, alignment: .leading)
                .background(ChatPalette.card)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay {
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(ChatPalette.border, lineWidth: 1)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                "Open shared post by \(post.authorName)"
            )
        }
    // MARK: Input

    private var inputBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let attachment {
                attachmentPreview(attachment)
            }

            if showEmoji {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.flexible()),
                        count: 8
                    )
                ) {
                    ForEach(emojis, id: \.self) { emoji in
                        Button(emoji) {
                            typingDraft.wrappedValue = draft + emoji
                            showEmoji = false
                        }
                        .font(.title3)
                        .frame(minHeight: 38)
                    }
                }
                .buttonStyle(.plain)
                .disabled(isSending)
            }

            HStack(spacing: 8) {
                Menu {
                    Button(
                        "Photo Library",
                        systemImage: "photo.on.rectangle"
                    ) {
                        showMediaPicker = true
                    }

                    Button("Files", systemImage: "folder") {
                        showFiles = true
                    }
                } label: {
                    Image(systemName: "paperclip")
                        .frame(width: 34, height: 44)
                }
                .accessibilityLabel("Attach photo or video")
                .disabled(isSending || isPreparingMedia)

                Button {
                    showEmoji.toggle()
                } label: {
                    Image(systemName: "face.smiling")
                        .frame(width: 34, height: 44)
                }
                .accessibilityLabel("Emoji picker")
                .disabled(isSending)

                TextField(
                    "",
                    text: typingDraft,
                    prompt: Text("Message...")
                        .foregroundColor(ChatPalette.muted)
                )
                .foregroundColor(PT.text)
                .focused($inputFocused)
                .disabled(isSending)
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
                        Circle()
                            .fill(canSend ? ChatPalette.blue : ChatPalette.chip)

                        if isSending {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(
                                    canSend ? Color.black : ChatPalette.muted
                                )
                        }
                    }
                    .frame(width: 44, height: 44)
                }
                .disabled(!canSend)
                .accessibilityLabel(
                    attachment.map {
                        "Send \($0.type.label.lowercased())"
                    } ?? "Send"
                )
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(ChatPalette.background)
    }

    private func attachmentPreview(
        _ attachment: DraftAttachment
    ) -> some View {

        HStack(spacing: 12) {
            switch attachment {
            case .image(let image):
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 72, height: 64)
                    .clipShape(.rect(cornerRadius: 8))
                    .accessibilityLabel("Selected photo")

            case .video(let file):
                Button {
                    playbackURL = file
                } label: {
                    ChatVideoThumbnail(
                        url: file,
                        size: CGSize(width: 72, height: 64)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Preview selected video")
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(attachment.type.label)
                    .font(.subheadline.weight(.semibold))

                Text(
                    isSending
                        ? "Sending…"
                        : "Tap the up arrow to send"
                )
                .font(.caption)
                .foregroundStyle(ChatPalette.muted)
            }

            Spacer()

            Button(
                "Remove attachment",
                systemImage: "xmark.circle"
            ) {
                replaceAttachment(nil)
            }
            .labelStyle(.iconOnly)
            .frame(width: 44, height: 44)
            .disabled(isSending)
        }
        .padding(8)
        .ptCard(radius: 12)
    }

    private var canSend: Bool {
        !isSending &&
        chat.id != nil &&
        !isPreparingMedia &&
        (
            attachment != nil ||
            !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        ) &&
        draft.utf8.count <= (attachment == nil ? 4000 : 3993)
    }
}

// MARK: Chat Video Thumbnail

private struct ChatVideoThumbnail: View {
    let url: URL
    let size: CGSize

    @State private var frame: UIImage?

    var body: some View {
        Color.clear
            .overlay {
                if let frame {
                    Image(uiImage: frame)
                        .resizable()
                        .scaledToFill()
                }
            }
            .background(ChatPalette.card)
            .overlay {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(.white)
                    .shadow(radius: 4)
            }
            .frame(width: size.width, height: size.height)
            .clipShape(.rect(cornerRadius: 12))
            .task(id: url) {
                frame = nil

                let generator = AVAssetImageGenerator(
                    asset: AVURLAsset(url: url)
                )

                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: 400, height: 400)

                guard let preview = try? await generator.image(at: .zero),
                      !Task.isCancelled else {
                    return
                }

                frame = UIImage(cgImage: preview.image)
            }
    }
}

// MARK: Chat Activity Label

private struct ChatActivityLabel: View {
    let userID: String

    var body: some View {
        SharedActivityLabel(userID: userID)
    }
}

#Preview {
    NavigationStack {
        ChatRoomView(
            chat: ChatThread(
                name: "Squad Zero",
                isGroup: true,
                memberIds: ["me", "zayed", "maya"],
                memberNames: [
                    "me": "Nova",
                    "zayed": "Zayed",
                    "maya": "Maya"
                ],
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
