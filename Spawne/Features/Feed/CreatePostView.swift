import SwiftUI
import PhotosUI
import AVKit

struct CreatePostView: View {
    let onPost: (String, String, String?, String?) async -> Bool

    @Environment(\.dismiss) private var dismiss

    @State private var postText = ""
    @State private var isPosting = false
    @State private var errorMessage: String?

    @State private var selectedImageItem: PhotosPickerItem?
    @State private var selectedVideoItem: PhotosPickerItem?

    @State private var selectedImage: UIImage?
    @State private var selectedVideoURL: URL?

    @State private var isLoadingMedia = false

    private let backgroundColor = Color(
        red: 14 / 255,
        green: 14 / 255,
        blue: 20 / 255
    )

    private let purpleColor = Color(
        red: 108 / 255,
        green: 43 / 255,
        blue: 217 / 255
    )

    private let mintColor = Color(
        red: 0,
        green: 245 / 255,
        blue: 212 / 255
    )

    var body: some View {
        ZStack {
            backgroundColor.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 20) {

                // MARK: Header

                HStack {
                    Text("Create Post")
                        .font(.largeTitle.bold())
                        .foregroundColor(.white)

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
                            .foregroundColor(.white)

                        Text("Sharing with everyone")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }

                // MARK: Text Editor

                VStack(alignment: .leading, spacing: 12) {
                    Text("What's on your mind?")
                        .font(.headline)
                        .foregroundColor(.white)

                    ZStack(alignment: .topLeading) {
                        if postText.isEmpty {
                            Text("Share your gaming moments...")
                                .foregroundColor(.gray)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 16)
                        }

                        TextEditor(text: $postText)
                            .scrollContentBackground(.hidden)
                            .foregroundColor(.white)
                            .tint(mintColor)
                            .frame(minHeight: 130)
                            .padding(5)
                    }
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    HStack {
                        Spacer()

                        Text("\(postText.count)/500")
                            .font(.caption2)
                            .foregroundColor(.gray)
                    }
                }

                // MARK: Media Options

                HStack(spacing: 12) {

                    PhotosPicker(
                        selection: $selectedImageItem,
                        matching: .images,
                        photoLibrary: .shared()
                    ) {
                        mediaButton(
                            title: "Photo",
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
                            title: "Video",
                            icon: "video"
                        )
                    }
                    .onChange(of: selectedVideoItem) { _, newItem in
                        Task {
                            await loadVideo(from: newItem)
                        }
                    }
                }

                // MARK: Loading Media

                if isLoadingMedia {
                    HStack {
                        ProgressView()
                            .tint(mintColor)

                        Text("Loading media...")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }

                // MARK: Image Preview

                if let selectedImage {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Selected Photo")
                                .font(.caption.bold())
                                .foregroundColor(.white)

                            Spacer()

                            removeMediaButton
                        }

                        Image(uiImage: selectedImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 220)
                            .clipShape(RoundedRectangle(cornerRadius: 15))
                    }
                }

                // MARK: Video Preview

                if let selectedVideoURL {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Selected Video")
                                .font(.caption.bold())
                                .foregroundColor(.white)

                            Spacer()

                            removeMediaButton
                        }

                        VideoPlayer(
                            player: AVPlayer(url: selectedVideoURL)
                        )
                        .frame(height: 200)
                        .clipShape(RoundedRectangle(cornerRadius: 15))
                    }
                }

                // MARK: Error Message

                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundColor(.red)
                }

                Spacer(minLength: 5)

                // MARK: Publish Button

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
                .disabled(
                    postText.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    ).isEmpty || isPosting || isLoadingMedia
                )
                .opacity(
                    postText.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    ).isEmpty || isPosting || isLoadingMedia ? 0.5 : 1
                )
            }
            .padding(20)
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Media Button

    private func mediaButton(
        title: String,
        icon: String
    ) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
            Text(title)
        }
        .font(.subheadline.weight(.medium))
        .foregroundColor(mintColor)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Remove Media

    private var removeMediaButton: some View {
        Button {
            selectedImage = nil
            selectedVideoURL = nil
            selectedImageItem = nil
            selectedVideoItem = nil
        } label: {
            Image(systemName: "xmark.circle.fill")
                .foregroundColor(.red)
                .font(.system(size: 18))
        }
    }

    // MARK: - Load Image

    @MainActor
    private func loadImage(from item: PhotosPickerItem?) async {
        guard let item else { return }

        isLoadingMedia = true
        errorMessage = nil

        selectedVideoURL = nil
        selectedVideoItem = nil
        selectedImage = nil

        do {
            if let data = try await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                selectedImage = image
            } else {
                errorMessage = "Couldn't load this photo."
            }
        } catch {
            errorMessage = "Couldn't load this photo."
            print("Image loading error: \(error.localizedDescription)")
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

        do {
            if let movie = try await item.loadTransferable(
                type: VideoTransferable.self
            ) {
                selectedVideoURL = movie.url
            } else {
                errorMessage = "Couldn't load this video."
            }
        } catch {
            errorMessage = "Couldn't load this video."
            print("Video loading error: \(error.localizedDescription)")
        }

        isLoadingMedia = false
    }

    // MARK: - Publish

    @MainActor
    private func publishPost() async {
        let trimmedText = postText.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !trimmedText.isEmpty else { return }

        guard trimmedText.count <= 500 else {
            errorMessage = "Your post must be 500 characters or less."
            return
        }

        isPosting = true
        errorMessage = nil

        do {
            var uploadedURL: String?
            var uploadedType: String?

            if let selectedImage {
                uploadedURL = try await CloudinaryService.shared
                    .uploadPostImage(selectedImage)

                uploadedType = "image"

            } else if let selectedVideoURL {
                uploadedURL = try await CloudinaryService.shared
                    .uploadPostVideo(from: selectedVideoURL)

                uploadedType = "video"
            }

            let success = await onPost(
                trimmedText,
                "Gaming",
                uploadedURL,
                uploadedType
            )

            isPosting = false

            if success {
                dismiss()
            } else {
                errorMessage = "Couldn't publish your post. Please try again."
            }

        } catch {
            isPosting = false
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Video Transferable

struct VideoTransferable: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let fileName = UUID().uuidString + ".mov"

            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent(fileName)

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
    CreatePostView { _, _, _, _ in
        return true
    }
}
