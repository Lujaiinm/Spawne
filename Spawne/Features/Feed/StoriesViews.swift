import SwiftUI
import PhotosUI
import AVKit
import AVFoundation
import UIKit

// MARK: - Create Story View

struct CreateStoryView: View {

    let onCreated: () async -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var selectedItem: PhotosPickerItem?
    @State private var selectedImage: UIImage?
    @State private var selectedVideoURL: URL?

    @State private var overlayText = ""
    @State private var textPositionX: Double = 0.5
    @State private var textPositionY: Double = 0.5

    @State private var isLoadingMedia = false
    @State private var isPublishing = false
    @State private var errorMessage: String?

    @State private var previewPlayer: AVPlayer?

    private var mint: Color { PT.highlight }
    private var background: Color { PT.bg }

    var body: some View {
        NavigationStack {
            ZStack {
                background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 18) {

                        Text("Create your story")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(PT.text)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        PhotosPicker(
                            selection: $selectedItem,
                            matching: .any(of: [.images, .videos])
                        ) {
                            HStack(spacing: 10) {
                                Image(systemName: "photo.on.rectangle")
                                Text("Choose photo or video")
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(mint)
                            .frame(maxWidth: .infinity)
                            .padding(14)
                            .background(PT.text.opacity(0.07))
                            .clipShape(RoundedRectangle(cornerRadius: 13))
                        }
                        .onChange(of: selectedItem) { _, newItem in
                            Task {
                                await loadMedia(newItem)
                            }
                        }

                        if isLoadingMedia {
                            ProgressView("Loading media...")
                                .tint(mint)
                        }

                        if selectedImage != nil || selectedVideoURL != nil {
                            storyPreview
                        } else {
                            ZStack {
                                RoundedRectangle(cornerRadius: 18)
                                    .fill(PT.text.opacity(0.05))

                                VStack(spacing: 10) {
                                    Image(systemName: "plus.square.dashed")
                                        .font(.system(size: 35))

                                    Text("Choose media to preview your story")
                                        .font(.system(size: 12))
                                }
                                .foregroundColor(PT.textSecondary)
                            }
                            .frame(height: 300)
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Add text to your story")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(PT.text)

                            TextField("Write something...", text: $overlayText)
                                .font(.system(size: 14))
                                .foregroundColor(PT.text)
                                .tint(mint)
                                .padding(13)
                                .background(PT.text.opacity(0.07))
                                .clipShape(RoundedRectangle(cornerRadius: 12))

                            Text("You can drag the text on the preview to change its position.")
                                .font(.system(size: 10))
                                .foregroundColor(PT.textSecondary)
                        }

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.system(size: 12))
                                .foregroundColor(PT.danger)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Button {
                            Task {
                                await publishStory()
                            }
                        } label: {
                            HStack {
                                if isPublishing {
                                    ProgressView()
                                        .tint(PT.onHighlight)
                                } else {
                                    Text("Share Story")
                                        .fontWeight(.bold)
                                }
                            }
                            .foregroundColor(PT.onHighlight)
                            .frame(maxWidth: .infinity)
                            .padding(15)
                            .background(mint)
                            .clipShape(Capsule())
                        }
                        .disabled(
                            (selectedImage == nil && selectedVideoURL == nil) ||
                            isPublishing ||
                            isLoadingMedia
                        )
                    }
                    .padding(20)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        previewPlayer?.pause()
                        dismiss()
                    }
                    .foregroundColor(PT.textSecondary)
                    .disabled(isPublishing)
                }
            }
            .toolbarTitleDisplayMode(.inline)
        }
        .onDisappear {
            previewPlayer?.pause()
        }
    }

    // MARK: - Preview

    private var storyPreview: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black

                if let selectedImage {
                    Image(uiImage: selectedImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                } else if let previewPlayer {
                    VideoPlayer(player: previewPlayer)
                }

                if !overlayText.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty {
                    Text(overlayText)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .padding(10)
                        .background(Color.black.opacity(0.45))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .position(
                            x: geometry.size.width * textPositionX,
                            y: geometry.size.height * textPositionY
                        )
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    let newX = value.location.x / geometry.size.width
                                    let newY = value.location.y / geometry.size.height

                                    textPositionX = min(max(newX, 0.1), 0.9)
                                    textPositionY = min(max(newY, 0.1), 0.9)
                                }
                        )
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))
        }
        .frame(height: 390)
    }

    // MARK: - Load Media

    @MainActor
    private func loadMedia(_ item: PhotosPickerItem?) async {
        guard let item else { return }

        isLoadingMedia = true
        errorMessage = nil
        selectedImage = nil
        selectedVideoURL = nil

        previewPlayer?.pause()
        previewPlayer = nil

        do {
            if let data = try await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                selectedImage = image

            } else if let video = try await item.loadTransferable(
                type: VideoTransferable.self
            ) {
                selectedVideoURL = video.url

                let player = AVPlayer(url: video.url)
                previewPlayer = player
                player.play()

            } else {
                errorMessage = "Couldn't load this photo or video."
            }

        } catch {
            errorMessage = "Couldn't load the selected media."
            print("Story media loading error: \(error.localizedDescription)")
        }

        isLoadingMedia = false
    }

    // MARK: - Publish Story

    @MainActor
    private func publishStory() async {
        guard selectedImage != nil || selectedVideoURL != nil else {
            errorMessage = "Please choose a photo or video first."
            return
        }

        isPublishing = true
        errorMessage = nil

        previewPlayer?.pause()

        do {
            let profile = try await ProfileAndTournamentService.shared.loadProfile()

            let displayName = profile.displayName.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            let gamertag = profile.gamertag.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            let authorName = !displayName.isEmpty
                ? displayName
                : (!gamertag.isEmpty ? gamertag : "Player")

            let mediaURL: String
            let mediaType: String

            if let selectedImage {
                mediaURL = try await CloudinaryService.shared.uploadPostImage(
                    selectedImage
                )
                mediaType = "image"

            } else if let selectedVideoURL {
                mediaURL = try await CloudinaryService.shared.uploadPostVideo(
                    from: selectedVideoURL
                )
                mediaType = "video"

            } else {
                throw StoryCreationError.noMedia
            }

            try await DatabaseService.shared.createStory(
                authorName: authorName,
                mediaURL: mediaURL,
                mediaType: mediaType,
                textOverlay: overlayText.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ),
                textPositionX: textPositionX,
                textPositionY: textPositionY
            )

            await onCreated()
            dismiss()

        } catch {
            errorMessage = "Couldn't publish your story. Please try again."
            print("Story publishing error: \(error.localizedDescription)")
        }

        isPublishing = false
    }
}

// MARK: - Story Creation Error

private enum StoryCreationError: Error {
    case noMedia
}

// MARK: - Story Viewer

struct StoryViewerView: View {

    let stories: [FeedStory]
    let initialStory: FeedStory
    let currentUserID: String
    let onUpdated: () async -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var currentIndex = 0
    @State private var replies: [FeedStoryReply] = []
    @State private var replyText = ""
    @State private var isLoadingReplies = false
    @State private var isSendingReply = false
    @State private var errorMessage: String?

    @State private var progress: CGFloat = 0
    @State private var player: AVPlayer?

    @FocusState private var isReplyFieldFocused: Bool

    @State private var replyToDelete: FeedStoryReply?
    @State private var showDeleteReplyConfirmation = false
    @State private var isDeletingReply = false

    @State private var showDeleteStoryConfirmation = false
    @State private var isDeletingStory = false

    private let mint = Color(red: 0.0, green: 0.96, blue: 0.83)
    private let imageDuration: Double = 5.0

    // MARK: - Pause State

    private var isStoryPaused: Bool {
        isReplyFieldFocused ||
        showDeleteReplyConfirmation ||
        isDeletingReply ||
        showDeleteStoryConfirmation ||
        isDeletingStory
    }

    // MARK: - Initialization

    init(
        stories: [FeedStory],
        initialStory: FeedStory,
        currentUserID: String,
        onUpdated: @escaping () async -> Void
    ) {
        self.stories = stories
        self.initialStory = initialStory
        self.currentUserID = currentUserID
        self.onUpdated = onUpdated

        let grouped = Dictionary(
            grouping: stories,
            by: \.authorId
        )

        let orderedGroups = grouped.values.sorted {
            let firstLatest = $0.map(\.createdAt).max() ?? .distantPast
            let secondLatest = $1.map(\.createdAt).max() ?? .distantPast
            return firstLatest > secondLatest
        }

        let orderedStories = orderedGroups.flatMap { group in
            group.sorted { $0.createdAt < $1.createdAt }
        }

        let firstIndex = orderedStories.firstIndex {
            $0.id == initialStory.id
        } ?? 0

        _currentIndex = State(initialValue: firstIndex)
    }

    // MARK: - Ordered Stories

    private var orderedStories: [FeedStory] {
        let grouped = Dictionary(
            grouping: stories,
            by: \.authorId
        )

        let orderedGroups = grouped.values.sorted {
            let firstLatest = $0.map(\.createdAt).max() ?? .distantPast
            let secondLatest = $1.map(\.createdAt).max() ?? .distantPast
            return firstLatest > secondLatest
        }

        return orderedGroups.flatMap { group in
            group.sorted { $0.createdAt < $1.createdAt }
        }
    }

    private var currentStory: FeedStory {
        orderedStories[
            min(
                max(currentIndex, 0),
                max(orderedStories.count - 1, 0)
            )
        ]
    }

    private var currentUserStories: [FeedStory] {
        orderedStories.filter {
            $0.authorId == currentStory.authorId
        }
    }

    private var storyIndexInUserGroup: Int {
        currentUserStories.firstIndex {
            $0.id == currentStory.id
        } ?? 0
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {

                storyContent

                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        PublicPlayerProfileLink(
                            playerID: currentStory.authorId,
                            name: currentStory.authorName
                        ) {
                            Text(currentStory.authorName)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                        }

                        Text("Story \(storyIndexInUserGroup + 1) of \(currentUserStories.count)")
                            .font(.system(size: 10))
                            .foregroundColor(.gray)
                    }

                    Spacer()

                    if currentStory.authorId == currentUserID {
                        Button {
                            isReplyFieldFocused = false
                            showDeleteStoryConfirmation = true
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.red)
                                .padding(10)
                                .background(Color.red.opacity(0.12))
                                .clipShape(Circle())
                        }
                        .disabled(isDeletingStory)
                    }

                    Button {
                        isReplyFieldFocused = false
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .padding(10)
                            .background(Color.white.opacity(0.12))
                            .clipShape(Circle())
                    }
                }
                .padding(15)

                Divider()
                    .overlay(Color.white.opacity(0.1))

                repliesSection

                replyInput
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: currentStory.id) {
            progress = 0
            replyText = ""
            isReplyFieldFocused = false
            replyToDelete = nil
            showDeleteReplyConfirmation = false
            showDeleteStoryConfirmation = false

            prepareCurrentMedia()
            await loadReplies()
            await runStoryTimer()
        }
        .onChange(of: isStoryPaused) { _, paused in
            if paused {
                player?.pause()
            } else if currentStory.mediaType == "video" {
                player?.play()
            }
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
        .alert(
            "Delete Reply?",
            isPresented: $showDeleteReplyConfirmation
        ) {
            Button("Cancel", role: .cancel) {
                replyToDelete = nil
            }

            Button("Delete", role: .destructive) {
                Task {
                    await deleteSelectedReply()
                }
            }
            .disabled(isDeletingReply)
        } message: {
            Text("Are you sure you want to delete this reply?")
        }
        .confirmationDialog(
            "Delete Story?",
            isPresented: $showDeleteStoryConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Story", role: .destructive) {
                Task {
                    await deleteCurrentStory()
                }
            }

            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This story and its replies will be deleted permanently.")
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Story Content

    private var storyContent: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {

                Color.black

                storyMedia
                    .frame(
                        width: geometry.size.width,
                        height: geometry.size.height
                    )

                if !currentStory.textOverlay.isEmpty {
                    Text(currentStory.textOverlay)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .padding(10)
                        .background(Color.black.opacity(0.45))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .position(
                            x: geometry.size.width * currentStory.textPositionX,
                            y: geometry.size.height * currentStory.textPositionY
                        )
                        .allowsHitTesting(false)
                }

                VStack(spacing: 0) {
                    HStack(spacing: 4) {
                        ForEach(currentUserStories.indices, id: \.self) { index in
                            GeometryReader { barGeometry in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color.white.opacity(0.35))

                                    Capsule()
                                        .fill(.white)
                                        .frame(
                                            width: barWidth(
                                                totalWidth: barGeometry.size.width,
                                                index: index
                                            )
                                        )
                                }
                            }
                            .frame(height: 3)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 12)

                    Spacer()
                }
                .allowsHitTesting(false)

                HStack(spacing: 0) {
                    Button {
                        previousStory()
                    } label: {
                        Color.clear
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isStoryPaused)

                    Button {
                        nextStory()
                    } label: {
                        Color.clear
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isStoryPaused)
                }
                .padding(.top, 35)
                .padding(.bottom, 5)
            }
            .clipShape(RoundedRectangle(cornerRadius: 15))
        }
        .frame(height: 440)
        .padding(.horizontal, 8)
        .padding(.top, 8)
    }

    private func barWidth(
        totalWidth: CGFloat,
        index: Int
    ) -> CGFloat {
        if index < storyIndexInUserGroup {
            return totalWidth
        }

        if index > storyIndexInUserGroup {
            return 0
        }

        return totalWidth * progress
    }

    // MARK: - Media

    @ViewBuilder
    private var storyMedia: some View {
        if currentStory.mediaType == "image" {

            AsyncImage(url: URL(string: currentStory.mediaURL)) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                case .failure:
                    mediaErrorView

                case .empty:
                    ProgressView()
                        .tint(mint)

                @unknown default:
                    mediaErrorView
                }
            }

        } else if currentStory.mediaType == "video" {

            if let player {
                StoryVideoSurface(player: player)
            } else {
                ProgressView()
                    .tint(mint)
            }

        } else {
            mediaErrorView
        }
    }

    private var mediaErrorView: some View {
        VStack(spacing: 8) {
            Image(systemName: "photo")
                .font(.system(size: 30))

            Text("Media unavailable")
                .font(.system(size: 12))
        }
        .foregroundColor(.gray)
    }

    // MARK: - Prepare Media

    @MainActor
    private func prepareCurrentMedia() {
        player?.pause()
        player = nil

        guard currentStory.mediaType == "video",
              let url = URL(string: currentStory.mediaURL) else {
            return
        }

        let item = AVPlayerItem(url: url)
        let newPlayer = AVPlayer(playerItem: item)

        newPlayer.actionAtItemEnd = .pause
        newPlayer.automaticallyWaitsToMinimizeStalling = true

        player = newPlayer

        if !isStoryPaused {
            newPlayer.play()
        }
    }

    // MARK: - Navigation

    private func nextStory() {
        guard !isStoryPaused else { return }
        guard !orderedStories.isEmpty else {
            dismiss()
            return
        }

        player?.pause()

        if currentIndex < orderedStories.count - 1 {
            currentIndex += 1
            progress = 0
            errorMessage = nil
        } else {
            dismiss()
        }
    }

    private func previousStory() {
        guard !isStoryPaused else { return }
        guard !orderedStories.isEmpty else { return }

        if progress > 0.15 {
            if currentStory.mediaType == "video" {
                player?.seek(to: .zero)
                player?.play()
            }

            progress = 0
            return
        }

        if currentIndex > 0 {
            player?.pause()
            currentIndex -= 1
            progress = 0
            errorMessage = nil
        } else {
            if currentStory.mediaType == "video" {
                player?.seek(to: .zero)
                player?.play()
            }

            progress = 0
        }
    }

    // MARK: - Story Timer

    @MainActor
    private func runStoryTimer() async {
        progress = 0

        if currentStory.mediaType == "image" {
            var elapsed: Double = 0

            while elapsed < imageDuration {
                if Task.isCancelled { return }

                try? await Task.sleep(
                    nanoseconds: 100_000_000
                )

                if Task.isCancelled { return }

                if !isStoryPaused {
                    elapsed += 0.1
                    progress = CGFloat(
                        min(elapsed / imageDuration, 1)
                    )
                }
            }

            if !Task.isCancelled && !isStoryPaused {
                nextStory()
            }

            return
        }

        guard currentStory.mediaType == "video",
              let player,
              let item = player.currentItem else {
            return
        }

        while !Task.isCancelled {
            if item.status == .failed {
                errorMessage = "Couldn't play this video."
                return
            }

            if !isStoryPaused {
                let duration = item.duration.seconds
                let currentTime = player.currentTime().seconds

                if duration.isFinite,
                   duration > 0,
                   currentTime.isFinite {

                    progress = CGFloat(
                        min(max(currentTime / duration, 0), 1)
                    )

                    if currentTime >= duration - 0.15 {
                        progress = 1

                        if !Task.isCancelled && !isStoryPaused {
                            nextStory()
                        }

                        return
                    }
                }
            }

            try? await Task.sleep(
                nanoseconds: 100_000_000
            )
        }
    }

    // MARK: - Replies

    private var repliesSection: some View {
        VStack(alignment: .leading, spacing: 10) {

            Text("Replies")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.white)

            if isLoadingReplies {

                ProgressView()
                    .tint(mint)
                    .frame(maxWidth: .infinity)
                    .padding()

            } else if replies.isEmpty {

                Text("No replies yet. Be the first to reply!")
                    .font(.system(size: 11))
                    .foregroundColor(.gray)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)

            } else {

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(replies) { reply in
                            HStack(alignment: .top, spacing: 8) {

                                VStack(alignment: .leading, spacing: 4) {
                                    PublicPlayerProfileLink(
                                        playerID: reply.authorId,
                                        name: reply.authorName
                                    ) {
                                        Text(reply.authorName)
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundColor(mint)
                                    }

                                    Text(reply.text)
                                        .font(.system(size: 12))
                                        .foregroundColor(.white)
                                        .fixedSize(
                                            horizontal: false,
                                            vertical: true
                                        )
                                }

                                Spacer(minLength: 4)

                                if reply.authorId == currentUserID {
                                    Button {
                                        isReplyFieldFocused = false
                                        replyToDelete = reply
                                        showDeleteReplyConfirmation = true
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(.red)
                                            .padding(7)
                                            .background(Color.red.opacity(0.12))
                                            .clipShape(Circle())
                                    }
                                    .disabled(isDeletingReply)
                                }
                            }
                            .frame(
                                maxWidth: .infinity,
                                alignment: .leading
                            )
                            .padding(10)
                            .background(Color.white.opacity(0.05))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 11))
                    .foregroundColor(.red)
            }
        }
        .padding(15)
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Delete Reply

    @MainActor
    private func deleteSelectedReply() async {
        guard let reply = replyToDelete else { return }
        guard reply.authorId == currentUserID else { return }

        isDeletingReply = true
        errorMessage = nil

        do {
            try await DatabaseService.shared.deleteStoryReply(
                storyId: currentStory.id,
                replyId: reply.id
            )

            replies.removeAll {
                $0.id == reply.id
            }

            replyToDelete = nil
            await onUpdated()

        } catch {
            errorMessage = "Couldn't delete your reply."

            print(
                "Story reply deletion error: \(error.localizedDescription)"
            )
        }

        isDeletingReply = false
    }

    // MARK: - Delete Story

    @MainActor
    private func deleteCurrentStory() async {
        guard currentStory.authorId == currentUserID else { return }

        isDeletingStory = true
        player?.pause()
        errorMessage = nil

        do {
            try await DatabaseService.shared.deleteStory(
                storyId: currentStory.id
            )

            await onUpdated()
            dismiss()

        } catch {
            errorMessage = "Couldn't delete your story."

            print(
                "Story deletion error: \(error.localizedDescription)"
            )
        }

        isDeletingStory = false
    }

    // MARK: - Reply Input

    private var replyInput: some View {
        HStack(spacing: 10) {

            TextField("Reply to story...", text: $replyText)
                .font(.system(size: 13))
                .foregroundColor(.white)
                .tint(mint)
                .padding(13)
                .background(Color.white.opacity(0.08))
                .clipShape(Capsule())
                .focused($isReplyFieldFocused)
                .submitLabel(.send)
                .onSubmit {
                    Task {
                        await sendReply()
                    }
                }

            Button {
                Task {
                    await sendReply()
                }
            } label: {
                Group {
                    if isSendingReply {
                        ProgressView()
                            .tint(.black)
                    } else {
                        Image(systemName: "paperplane.fill")
                    }
                }
                .foregroundColor(.black)
                .frame(width: 44, height: 44)
                .background(mint)
                .clipShape(Circle())
            }
            .disabled(
                replyText.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty || isSendingReply
            )
        }
        .padding(14)
    }

    // MARK: - Load Replies

    @MainActor
    private func loadReplies() async {
        isLoadingReplies = true
        errorMessage = nil
        replies = []

        do {
            replies = try await DatabaseService.shared.fetchStoryReplies(
                storyId: currentStory.id
            )
        } catch {
            errorMessage = "Couldn't load replies."

            print(
                "Story replies loading error: \(error.localizedDescription)"
            )
        }

        isLoadingReplies = false
    }

    // MARK: - Send Reply

    @MainActor
    private func sendReply() async {
        let trimmed = replyText.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !trimmed.isEmpty else { return }
        guard !isSendingReply else { return }

        isSendingReply = true
        errorMessage = nil

        do {
            let profile = try await ProfileAndTournamentService.shared.loadProfile()

            let displayName = profile.displayName.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            let gamertag = profile.gamertag.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            let authorName = !displayName.isEmpty
                ? displayName
                : (!gamertag.isEmpty ? gamertag : "Player")

            _ = try await DatabaseService.shared.addStoryReply(
                storyId: currentStory.id,
                authorName: authorName,
                text: trimmed
            )

            replyText = ""
            isReplyFieldFocused = false

            await loadReplies()
            await onUpdated()

        } catch {
            errorMessage = "Couldn't send your reply."

            print(
                "Story reply error: \(error.localizedDescription)"
            )
        }

        isSendingReply = false
    }
}

// MARK: - Video Surface

private struct StoryVideoSurface: UIViewRepresentable {

    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        return view
    }

    func updateUIView(
        _ uiView: PlayerLayerView,
        context: Context
    ) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
    }

    static func dismantleUIView(
        _ uiView: PlayerLayerView,
        coordinator: ()
    ) {
        uiView.playerLayer.player = nil
    }
}

private final class PlayerLayerView: UIView {

    override class var layerClass: AnyClass {
        AVPlayerLayer.self
    }

    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }
}
