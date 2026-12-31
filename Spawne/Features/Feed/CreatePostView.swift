import SwiftUI
import PhotosUI
import AVKit
import AVFoundation
import UIKit
import UniformTypeIdentifiers

struct CreatePostView: View {
    let availableGames: [String]
    let onPost: (String, String, String?, String?) async -> Bool

    @Environment(\.dismiss) private var dismiss

    @State private var postText = ""
    @State private var selectedGame = ""
    @State private var isPosting = false
    @State private var errorMessage: String?

    @State private var selectedImageItem: PhotosPickerItem?
    @State private var selectedVideoItem: PhotosPickerItem?

    @State private var selectedImage: UIImage?
    @State private var selectedVideoURL: URL?

    @State private var videoDuration: Double = 0
    @State private var trimStart: Double = 0
    @State private var trimEnd: Double = 0

    @State private var isLoadingMedia = false

    // Global reward theme
    private var backgroundColor: Color { PT.bg }
    private var purpleColor: Color { PT.accent }
    private var mintColor: Color { PT.highlight }

    private var hasMedia: Bool {
        selectedImage != nil || selectedVideoURL != nil
    }

    private var hasCaption: Bool {
        !postText.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty
    }

    private var canPublish: Bool {
        (hasCaption || hasMedia) &&
        !isPosting &&
        !isLoadingMedia
    }

    var body: some View {
        ZStack {
            backgroundColor.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {

                    // MARK: Header

                    HStack {
                        Text("Create Post")
                            .font(.largeTitle.bold())
                            .foregroundColor(PT.text)

                        Spacer()

                        Image(systemName: "sparkles")
                            .foregroundColor(mintColor)
                            .font(.title2)
                    }

                    // MARK: Profile

                    HStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.system(size: 45))
                            .foregroundColor(purpleColor)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Your Profile")
                                .font(.headline)
                                .foregroundColor(PT.text)

                            Text("Sharing with everyone")
                                .font(.caption)
                                .foregroundColor(PT.textSecondary)
                        }
                    }

                    // MARK: Caption

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("What's on your mind?")
                                .font(.headline)
                                .foregroundColor(PT.text)

                            Spacer()

                            Text("Optional")
                                .font(.caption)
                                .foregroundColor(mintColor)
                        }

                        ZStack(alignment: .topLeading) {
                            if postText.isEmpty {
                                Text("Share your gaming moments...")
                                    .foregroundColor(PT.textSecondary)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 16)
                                    .allowsHitTesting(false)
                            }

                            TextEditor(text: $postText)
                                .scrollContentBackground(.hidden)
                                .foregroundColor(PT.text)
                                .tint(mintColor)
                                .frame(minHeight: 130)
                                .padding(5)
                                .onChange(of: postText) { _, newValue in
                                    if newValue.count > 500 {
                                        postText = String(
                                            newValue.prefix(500)
                                        )
                                    }
                                }
                        }
                        .background(PT.text.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 16))

                        HStack {
                            Spacer()

                            Text("\(postText.count)/500")
                                .font(.caption2)
                                .foregroundColor(PT.textSecondary)
                        }
                    }

                    // MARK: Game

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Game")
                                .font(.headline)
                                .foregroundColor(PT.text)

                            Spacer()

                            Text("Optional")
                                .font(.caption)
                                .foregroundColor(mintColor)
                        }

                        TextField("Enter a game or leave blank for General", text: $selectedGame)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .padding(14)
                            .foregroundColor(PT.text)
                            .background(PT.text.opacity(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 12))

                        if !availableGames.isEmpty {
                            Text("Recently used games")
                                .font(.caption)
                                .foregroundColor(PT.textSecondary)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(availableGames, id: \.self) { game in
                                        Button {
                                            selectedGame = game
                                        } label: {
                                            Text(game)
                                                .font(.caption.weight(.semibold))
                                                .foregroundColor(
                                                    selectedGame.caseInsensitiveCompare(game) == .orderedSame
                                                        ? .white : mintColor
                                                )
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 8)
                                                .background {
                                                    Capsule().fill(
                                                        selectedGame.caseInsensitiveCompare(game) == .orderedSame
                                                            ? purpleColor : PT.text.opacity(0.07)
                                                    )
                                                }
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }

                        Text("Add a game to help others discover relevant posts.")
                            .font(.caption2)
                            .foregroundColor(PT.textSecondary)
                    }

                    // MARK: Media Options

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Add Media")
                            .font(.headline)
                            .foregroundColor(PT.text)

                        HStack(spacing: 10) {
                            PhotosPicker(
                                selection: $selectedImageItem,
                                matching: .images,
                                photoLibrary: .shared()
                            ) {
                                mediaButton(
                                    title: "Photo Library",
                                    icon: "photo"
                                )
                            }
                            .onChange(of: selectedImageItem) { _, newItem in
                                Task {
                                    await loadImage(from: newItem)
                                }
                            }

                            PhotosPicker(
                                selection: $selectedVideoItem,
                                matching: .videos,
                                photoLibrary: .shared()
                            ) {
                                mediaButton(
                                    title: "Video Library",
                                    icon: "video"
                                )
                            }
                            .onChange(of: selectedVideoItem) { _, newItem in
                                Task {
                                    await loadVideo(from: newItem)
                                }
                            }
                        }
                    }

                    // MARK: Loading

                    if isLoadingMedia {
                        HStack {
                            ProgressView()
                                .tint(mintColor)

                            Text("Loading media...")
                                .font(.caption)
                                .foregroundColor(PT.textSecondary)
                        }
                    }

                    // MARK: Image Preview

                    if let selectedImage {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Selected Photo")
                                    .font(.caption.bold())
                                    .foregroundColor(PT.text)

                                Spacer()

                                removeMediaButton
                            }

                            Image(uiImage: selectedImage)
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: 250)
                                .clipShape(
                                    RoundedRectangle(cornerRadius: 15)
                                )
                        }
                    }

                    // MARK: Video Preview

                    if let selectedVideoURL {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Selected Video")
                                    .font(.caption.bold())
                                    .foregroundColor(PT.text)

                                Spacer()

                                removeMediaButton
                            }

                            VideoPreview(url: selectedVideoURL)
                                .frame(height: 210)
                                .clipShape(
                                    RoundedRectangle(cornerRadius: 15)
                                )

                            // MARK: Video Trimming

                            if videoDuration > 0.5 {
                                VStack(alignment: .leading, spacing: 14) {
                                    Text("Trim Video")
                                        .font(.headline)
                                        .foregroundColor(PT.text)

                                    Text("Select the start and end of your video.")
                                        .font(.caption)
                                        .foregroundColor(PT.textSecondary)

                                    // Start time

                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            Text("Start")
                                            Spacer()
                                            Text(formatTime(trimStart))
                                                .monospacedDigit()
                                        }
                                        .font(.caption)
                                        .foregroundColor(mintColor)

                                        Slider(
                                            value: $trimStart,
                                            in: 0...max(
                                                videoDuration - 0.5,
                                                0.5
                                            )
                                        )
                                        .tint(purpleColor)
                                        .onChange(of: trimStart) { _, value in
                                            if trimEnd < value + 0.5 {
                                                trimEnd = min(
                                                    value + 0.5,
                                                    videoDuration
                                                )
                                            }
                                        }
                                    }

                                    // End time

                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            Text("End")
                                            Spacer()
                                            Text(formatTime(trimEnd))
                                                .monospacedDigit()
                                        }
                                        .font(.caption)
                                        .foregroundColor(mintColor)

                                        Slider(
                                            value: $trimEnd,
                                            in: max(
                                                trimStart + 0.5,
                                                0.5
                                            )...max(videoDuration, 0.5)
                                        )
                                        .tint(purpleColor)
                                        .onChange(of: trimEnd) { _, value in
                                            if value < trimStart + 0.5 {
                                                trimStart = max(
                                                    value - 0.5,
                                                    0
                                                )
                                            }
                                        }
                                    }

                                    // Selected duration

                                    HStack {
                                        Text("Selected duration")
                                            .foregroundColor(
                                                PT.textSecondary
                                            )

                                        Spacer()

                                        Text(
                                            formatTime(
                                                max(trimEnd - trimStart, 0)
                                            )
                                        )
                                        .foregroundColor(PT.text)
                                        .monospacedDigit()
                                    }
                                    .font(.caption)

                                    // Reset

                                    Button {
                                        trimStart = 0
                                        trimEnd = videoDuration
                                    } label: {
                                        Label(
                                            "Reset Trim",
                                            systemImage: "arrow.counterclockwise"
                                        )
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(mintColor)
                                    }
                                }
                                .padding(14)
                                .background(PT.text.opacity(0.06))
                                .clipShape(
                                    RoundedRectangle(cornerRadius: 14)
                                )
                            }
                        }
                    }

                    // MARK: Error

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundColor(.red)
                    }

                    // MARK: Publish

                    Button {
                        Task {
                            await publishPost()
                        }
                    } label: {
                        HStack(spacing: 10) {
                            if isPosting {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text("Post")
                                    .font(.headline)

                                Image(systemName: "arrow.up.right")
                            }
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(purpleColor)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(!canPublish)
                    .opacity(canPublish ? 1 : 0.5)
                }
                .padding(20)
            }
        }
    }

    // MARK: - Media Button

    private func mediaButton(
        title: String,
        icon: String
    ) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)

            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .font(.subheadline.weight(.medium))
        .foregroundColor(mintColor)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .background(PT.text.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Remove Media

    private var removeMediaButton: some View {
        Button {
            selectedImage = nil
            selectedVideoURL = nil
            selectedImageItem = nil
            selectedVideoItem = nil
            resetVideoTrim()
            errorMessage = nil
        } label: {
            Image(systemName: "xmark.circle.fill")
                .foregroundColor(.red)
                .font(.system(size: 18))
        }
    }

    private func resetVideoTrim() {
        videoDuration = 0
        trimStart = 0
        trimEnd = 0
    }

    // MARK: - Load Image

    @MainActor
    private func loadImage(from item: PhotosPickerItem?) async {
        guard let item else { return }

        isLoadingMedia = true
        errorMessage = nil

        selectedImage = nil
        selectedVideoURL = nil
        selectedVideoItem = nil
        resetVideoTrim()

        do {
            if let data = try await item.loadTransferable(
                type: Data.self
            ),
            let image = UIImage(data: data) {
                selectedImage = image
            } else {
                errorMessage = "Couldn't load this photo."
            }
        } catch {
            errorMessage =
                "Couldn't load this photo: \(error.localizedDescription)"
        }

        isLoadingMedia = false
    }

    // MARK: - Load Video

    @MainActor
    private func loadVideo(from item: PhotosPickerItem?) async {
        guard let item else { return }

        isLoadingMedia = true
        errorMessage = nil

        selectedImage = nil
        selectedImageItem = nil
        selectedVideoURL = nil
        resetVideoTrim()

        do {
            guard let movie = try await item.loadTransferable(
                type: VideoTransferable.self
            ) else {
                errorMessage =
                    "Couldn't load this video. Try another video from Photos."
                isLoadingMedia = false
                return
            }

            let asset = AVURLAsset(url: movie.url)
            let duration = try await asset.load(.duration)
            let seconds = CMTimeGetSeconds(duration)

            guard seconds.isFinite, seconds > 0.5 else {
                errorMessage = "This video is too short or invalid."
                isLoadingMedia = false
                return
            }

            selectedVideoURL = movie.url
            videoDuration = seconds
            trimStart = 0
            trimEnd = seconds

        } catch {
            errorMessage =
                "Couldn't load this video: \(error.localizedDescription)"
        }

        isLoadingMedia = false
    }

    // MARK: - Export Trimmed Video

    private func exportTrimmedVideo(
        from sourceURL: URL,
        start: Double,
        end: Double
    ) async throws -> URL {

        let asset = AVURLAsset(url: sourceURL)

        guard let exportSession = AVAssetExportSession(
            asset: asset,
            presetName: AVAssetExportPresetHighestQuality
        ) else {
            throw NSError(
                domain: "Spawne.VideoTrim",
                code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "Couldn't prepare the video for trimming."
                ]
            )
        }

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mov")

        exportSession.outputURL = outputURL
        exportSession.outputFileType = .mov
        exportSession.shouldOptimizeForNetworkUse = true

        exportSession.timeRange = CMTimeRange(
            start: CMTime(
                seconds: start,
                preferredTimescale: 600
            ),
            duration: CMTime(
                seconds: end - start,
                preferredTimescale: 600
            )
        )

        try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<Void, Error>) in

            exportSession.exportAsynchronously {
                switch exportSession.status {
                case .completed:
                    continuation.resume()

                case .failed:
                    continuation.resume(
                        throwing: exportSession.error ?? NSError(
                            domain: "Spawne.VideoTrim",
                            code: 2,
                            userInfo: [
                                NSLocalizedDescriptionKey:
                                    "Video trimming failed."
                            ]
                        )
                    )

                case .cancelled:
                    continuation.resume(
                        throwing: NSError(
                            domain: "Spawne.VideoTrim",
                            code: 3,
                            userInfo: [
                                NSLocalizedDescriptionKey:
                                    "Video export was cancelled."
                            ]
                        )
                    )

                default:
                    continuation.resume(
                        throwing: NSError(
                            domain: "Spawne.VideoTrim",
                            code: 4,
                            userInfo: [
                                NSLocalizedDescriptionKey:
                                    "Video export did not finish."
                            ]
                        )
                    )
                }
            }
        }

        return outputURL
    }

    // MARK: - Publish

    @MainActor
    private func publishPost() async {
        let trimmedText = postText.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard trimmedText.count <= 500 else {
            errorMessage = "Your post must be 500 characters or less."
            return
        }

        guard !trimmedText.isEmpty || hasMedia else {
            errorMessage =
                "Add a caption, photo, or video before posting."
            return
        }

        isPosting = true
        errorMessage = nil

        var temporaryTrimmedURL: URL?

        do {
            var uploadedURL: String?
            var uploadedType: String?

            if let selectedImage {
                uploadedURL = try await CloudinaryService.shared
                    .uploadPostImage(selectedImage)

                uploadedType = "image"

            } else if let selectedVideoURL {
                let selectedDuration = trimEnd - trimStart

                guard selectedDuration >= 0.5 else {
                    throw NSError(
                        domain: "Spawne.VideoTrim",
                        code: 5,
                        userInfo: [
                            NSLocalizedDescriptionKey:
                                "Select at least half a second of video."
                        ]
                    )
                }

                let videoToUpload: URL

                if trimStart > 0.05 ||
                    trimEnd < videoDuration - 0.05 {

                    let trimmedURL = try await exportTrimmedVideo(
                        from: selectedVideoURL,
                        start: trimStart,
                        end: trimEnd
                    )

                    temporaryTrimmedURL = trimmedURL
                    videoToUpload = trimmedURL

                } else {
                    videoToUpload = selectedVideoURL
                }

                uploadedURL = try await CloudinaryService.shared
                    .uploadPostVideo(from: videoToUpload)

                uploadedType = "video"
            }

            let game = selectedGame.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            let success = await onPost(
                trimmedText,
                game.isEmpty ? "General" : game,
                uploadedURL,
                uploadedType
            )

            if let temporaryTrimmedURL {
                try? FileManager.default.removeItem(
                    at: temporaryTrimmedURL
                )
            }

            isPosting = false

            if success {
                dismiss()
            } else {
                errorMessage =
                    "Couldn't publish your post. Please try again."
            }

        } catch {
            if let temporaryTrimmedURL {
                try? FileManager.default.removeItem(
                    at: temporaryTrimmedURL
                )
            }

            isPosting = false
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Helpers

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite else {
            return "00:00"
        }

        let totalSeconds = max(Int(seconds), 0)
        let minutes = totalSeconds / 60
        let remainingSeconds = totalSeconds % 60

        return String(
            format: "%02d:%02d",
            minutes,
            remainingSeconds
        )
    }
}

// MARK: - Video Preview

private struct VideoPreview: View {
    let url: URL

    var body: some View {
        VideoPlayer(player: AVPlayer(url: url))
    }
}

// MARK: - Video Transferable

struct VideoTransferable: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension("mov")

            try FileManager.default.copyItem(
                at: received.file,
                to: destination
            )

            return VideoTransferable(url: destination)
        }
    }
}

// MARK: - Preview

#Preview {
    HomeFeedView()
        .preferredColorScheme(.dark)
}

// MARK: - Feed Video Player

private struct FeedVideoPlayer: View {
    let url: URL

    @State private var player: AVPlayer

    init(url: URL) {
        self.url = url
        _player = State(initialValue: AVPlayer(url: url))
    }

    var body: some View {
        VideoPlayer(player: player)
            .onDisappear {
                player.pause()
            }
    }
}
