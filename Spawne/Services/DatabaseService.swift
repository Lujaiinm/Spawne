import SwiftUI
import Foundation
import FirebaseFirestore
import FirebaseAuth

// MARK: - Story Model

struct FeedStory: Identifiable {
    let id: String
    let authorId: String
    let authorName: String
    let mediaURL: String
    let mediaType: String
    let textOverlay: String
    let textPositionX: Double
    let textPositionY: Double
    let createdAt: Date
    let expiresAt: Date
}

// MARK: - Story Reply Model

struct FeedStoryReply: Identifiable {
    let id: String
    let authorId: String
    let authorName: String
    let text: String
    let createdAt: Date
}

@MainActor
final class DatabaseService {

    static let shared = DatabaseService()
    private let db = Firestore.firestore()

    private init() {}

    // MARK: - Authentication

    private func currentUserID() async throws -> String {
        try await AuthService.shared.signInIfNeeded()
    }

    func getCurrentUserID() async throws -> String {
        try await currentUserID()
    }

    // MARK: - Create Post

    func createPost(
        authorName: String,
        content: String,
        game: String,
        mediaURL: String? = nil,
        mediaType: String? = nil
    ) async throws {

        let userId = try await currentUserID()

        let trimmedContent = content.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        let validMediaURL = mediaURL?.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        let hasMedia = {
            guard
                let validMediaURL,
                !validMediaURL.isEmpty,
                let mediaType,
                mediaType == "image" || mediaType == "video"
            else {
                return false
            }

            return true
        }()

        guard !trimmedContent.isEmpty || hasMedia else {
            throw NSError(
                domain: "Spawne",
                code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "Add a caption or select an image or video."
                ]
            )
        }

        var post: [String: Any] = [
            "authorId": userId,
            "authorName": authorName,
            "content": trimmedContent,
            "game": game,
            "createdAt": FieldValue.serverTimestamp()
        ]

        if hasMedia, let validMediaURL, let mediaType {
            post["mediaURL"] = validMediaURL
            post["mediaType"] = mediaType
        }

        try await db.collection("posts").addDocument(data: post)
    }

    // MARK: - Fetch Posts

    func fetchPosts() async throws -> [FeedPost] {

        _ = try await currentUserID()

        let snapshot = try await db.collection("posts")
            .order(by: "createdAt", descending: true)
            .getDocuments()

        var result: [FeedPost] = []

        for document in snapshot.documents {

            let data = document.data()

            guard
                let authorName = data["authorName"] as? String,
                let game = data["game"] as? String
            else {
                continue
            }

            let content = data["content"] as? String ?? ""

            let authorId = data["authorId"] as? String
            let mediaURL = data["mediaURL"] as? String
            let mediaType = data["mediaType"] as? String

            let createdAt =
                (data["createdAt"] as? Timestamp)?.dateValue()
                ?? Date.distantPast

            let hasContent = !content.trimmingCharacters(
                in: .whitespacesAndNewlines
            ).isEmpty

            let hasMedia = {
                guard
                    let mediaURL,
                    !mediaURL.isEmpty,
                    let mediaType,
                    mediaType == "image" || mediaType == "video"
                else {
                    return false
                }

                return true
            }()

            guard hasContent || hasMedia else {
                continue
            }

            async let likesRequest = document.reference
                .collection("likes")
                .getDocuments()

            async let commentsRequest = document.reference
                .collection("comments")
                .order(by: "createdAt")
                .getDocuments()

            async let avatarRequest = fetchAvatarURL(for: authorId)

            let likesSnapshot = try await likesRequest
            let commentsSnapshot = try await commentsRequest
            let avatarURL = await avatarRequest

            let comments = commentsSnapshot.documents.compactMap {
                commentDocument -> FeedComment? in

                let commentData = commentDocument.data()

                guard let text = commentData["text"] as? String else {
                    return nil
                }

                let commentAuthor =
                    commentData["authorName"] as? String ?? "Unknown Player"

                return FeedComment(
                    id: commentDocument.documentID,
                    authorName: commentAuthor,
                    text: text,
                    authorID: commentData["authorId"] as? String
                )
            }

            let post = FeedPost(
                firestoreID: document.documentID,
                authorId: authorId,
                avatarURL: avatarURL,
                author: authorName,
                initials: String(authorName.prefix(1)).uppercased(),
                game: game,
                time: "Recently",
                content: content,
                likes: likesSnapshot.documents.count,
                comments: comments,
                imageSymbol: "gamecontroller.fill",
                avatarColor: .purple,
                gradientColors: [.purple, .blue],
                verified: false,
                isFollowing: false,
                mediaURL: mediaURL,
                mediaType: mediaType,
                createdAt: createdAt
            )

            result.append(post)
        }

        return result
    }
    private func fetchAvatarURL(for authorID: String?) async -> String? {
        guard let authorID, !authorID.isEmpty else { return nil }

        do {
            let snapshot = try await db.collection("playerProfilePhotos")
                .document(authorID)
                .getDocument()

            return CloudinaryService.imageURL(
                snapshot.data()?["avatarURL"] as? String
            )?.absoluteString
        } catch {
            // A missing profile photo should never prevent the post from loading.
            return nil
        }
    }

    // MARK: - Fetch Single Post

    func fetchPost(postId: String) async throws -> FeedPost {

        _ = try await currentUserID()

        let document = try await db.collection("posts")
            .document(postId)
            .getDocument()

        guard document.exists,
              let data = document.data(),
              let authorName = data["authorName"] as? String,
              let game = data["game"] as? String else {

            throw NSError(
                domain: "Spawne",
                code: 404,
                userInfo: [
                    NSLocalizedDescriptionKey: "Post not found."
                ]
            )
        }

        let content = data["content"] as? String ?? ""
        let authorId = data["authorId"] as? String
        let mediaURL = data["mediaURL"] as? String
        let mediaType = data["mediaType"] as? String

        let createdAt =
            (data["createdAt"] as? Timestamp)?.dateValue()
            ?? Date.distantPast

        async let likesRequest = document.reference
            .collection("likes")
            .getDocuments()

        async let commentsRequest = document.reference
            .collection("comments")
            .order(by: "createdAt")
            .getDocuments()

        let likesSnapshot = try await likesRequest
        let commentsSnapshot = try await commentsRequest

        let comments = commentsSnapshot.documents.compactMap {
            commentDocument -> FeedComment? in

            let commentData = commentDocument.data()

            guard let text = commentData["text"] as? String else {
                return nil
            }

            return FeedComment(
                id: commentDocument.documentID,
                authorName: commentData["authorName"] as? String ?? "Unknown Player",
                text: text,
                authorID: commentData["authorId"] as? String
            )
        }

        return FeedPost(
            firestoreID: document.documentID,
            authorId: authorId,
            author: authorName,
            initials: String(authorName.prefix(1)).uppercased(),
            game: game,
            time: "Recently",
            content: content,
            likes: likesSnapshot.documents.count,
            comments: comments,
            imageSymbol: "gamecontroller.fill",
            avatarColor: .purple,
            gradientColors: [.purple, .blue],
            verified: false,
            isFollowing: false,
            mediaURL: mediaURL,
            mediaType: mediaType,
            createdAt: createdAt
        )
    }

    // MARK: - Stories

    func createStory(
        authorName: String,
        mediaURL: String,
        mediaType: String,
        textOverlay: String,
        textPositionX: Double,
        textPositionY: Double
    ) async throws {

        let userId = try await currentUserID()

        guard mediaType == "image" || mediaType == "video" else {
            throw NSError(
                domain: "Spawne",
                code: 10,
                userInfo: [
                    NSLocalizedDescriptionKey: "Invalid story media type."
                ]
            )
        }

        let trimmedText = textOverlay.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        let now = Date()
        let expiryDate = now.addingTimeInterval(24 * 60 * 60)

        let story: [String: Any] = [
            "authorId": userId,
            "authorName": authorName,
            "mediaURL": mediaURL,
            "mediaType": mediaType,
            "textOverlay": trimmedText,
            "textPositionX": min(max(textPositionX, 0), 1),
            "textPositionY": min(max(textPositionY, 0), 1),
            "createdAt": FieldValue.serverTimestamp(),
            "expiresAt": Timestamp(date: expiryDate)
        ]

        try await db.collection("stories").addDocument(data: story)
    }

    // MARK: - Fetch Active Stories

    func fetchStories() async throws -> [FeedStory] {

        _ = try await currentUserID()

        let snapshot = try await db.collection("stories")
            .order(by: "createdAt", descending: true)
            .getDocuments()

        let now = Date()

        let stories = snapshot.documents.compactMap {
            document -> FeedStory? in

            let data = document.data()

            guard
                let authorId = data["authorId"] as? String,
                let authorName = data["authorName"] as? String,
                let mediaURL = data["mediaURL"] as? String,
                let mediaType = data["mediaType"] as? String,
                let createdTimestamp = data["createdAt"] as? Timestamp,
                let expiryTimestamp = data["expiresAt"] as? Timestamp
            else {
                return nil
            }

            let expiryDate = expiryTimestamp.dateValue()

            guard expiryDate > now else {
                return nil
            }

            return FeedStory(
                id: document.documentID,
                authorId: authorId,
                authorName: authorName,
                mediaURL: mediaURL,
                mediaType: mediaType,
                textOverlay: data["textOverlay"] as? String ?? "",
                textPositionX: data["textPositionX"] as? Double ?? 0.5,
                textPositionY: data["textPositionY"] as? Double ?? 0.5,
                createdAt: createdTimestamp.dateValue(),
                expiresAt: expiryDate
            )
        }

        return stories
    }
    func deleteStory(storyId: String) async throws {
        guard let userID = Auth.auth().currentUser?.uid else {
            throw NSError(
                domain: "DatabaseService",
                code: 401,
                userInfo: [
                    NSLocalizedDescriptionKey: "User is not authenticated."
                ]
            )
        }

        let storyRef = db.collection("stories").document(storyId)

        let snapshot = try await storyRef.getDocument()

        guard snapshot.exists else {
            throw NSError(
                domain: "DatabaseService",
                code: 404,
                userInfo: [
                    NSLocalizedDescriptionKey: "Story not found."
                ]
            )
        }

        guard snapshot.data()?["authorId"] as? String == userID else {
            throw NSError(
                domain: "DatabaseService",
                code: 403,
                userInfo: [
                    NSLocalizedDescriptionKey: "You can only delete your own stories."
                ]
            )
        }

        let replies = try await storyRef.collection("replies").getDocuments()

        for reply in replies.documents {
            try await reply.reference.delete()
        }

        try await storyRef.delete()
    }

    // MARK: - Add Story Reply

    func addStoryReply(
        storyId: String,
        authorName: String,
        text: String
    ) async throws -> FeedStoryReply {

        let userId = try await currentUserID()

        let trimmedText = text.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !trimmedText.isEmpty else {
            throw NSError(
                domain: "Spawne",
                code: 11,
                userInfo: [
                    NSLocalizedDescriptionKey: "Reply cannot be empty."
                ]
            )
        }

        let reply: [String: Any] = [
            "authorId": userId,
            "authorName": authorName,
            "text": trimmedText,
            "createdAt": FieldValue.serverTimestamp()
        ]

        let reference = try await db.collection("stories")
            .document(storyId)
            .collection("replies")
            .addDocument(data: reply)

        return FeedStoryReply(
            id: reference.documentID,
            authorId: userId,
            authorName: authorName,
            text: trimmedText,
            createdAt: Date()
        )
    }

    // MARK: - Fetch Story Replies

    func fetchStoryReplies(
        storyId: String
    ) async throws -> [FeedStoryReply] {

        _ = try await currentUserID()

        let snapshot = try await db.collection("stories")
            .document(storyId)
            .collection("replies")
            .order(by: "createdAt")
            .getDocuments()

        return snapshot.documents.compactMap { document in

            let data = document.data()

            guard
                let authorId = data["authorId"] as? String,
                let authorName = data["authorName"] as? String,
                let text = data["text"] as? String
            else {
                return nil
            }

            let timestamp = data["createdAt"] as? Timestamp

            return FeedStoryReply(
                id: document.documentID,
                authorId: authorId,
                authorName: authorName,
                text: text,
                createdAt: timestamp?.dateValue() ?? Date()
            )
        }
    }

    // MARK: - Delete Story Reply

    func deleteStoryReply(
        storyId: String,
        replyId: String
    ) async throws {

        _ = try await currentUserID()

        try await db.collection("stories")
            .document(storyId)
            .collection("replies")
            .document(replyId)
            .delete()
    }

    // MARK: - Fetch Following User IDs

    func fetchFollowingUserIDs(
        userID: String
    ) async throws -> Set<String> {

        let snapshot = try await db.collection("users")
            .document(userID)
            .collection("following")
            .getDocuments()

        return Set(
            snapshot.documents.map { $0.documentID }
        )
    }

    // MARK: - Edit Post

    func updatePost(
        postId: String,
        content: String
    ) async throws {

        _ = try await currentUserID()

        let trimmedContent = content.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        let postReference = db.collection("posts").document(postId)
        let existingPost = try await postReference.getDocument()
        let data = existingPost.data() ?? [:]

        let mediaURL = data["mediaURL"] as? String
        let mediaType = data["mediaType"] as? String

        let hasMedia = {
            guard
                let mediaURL,
                !mediaURL.isEmpty,
                let mediaType,
                mediaType == "image" || mediaType == "video"
            else {
                return false
            }

            return true
        }()

        guard !trimmedContent.isEmpty || hasMedia else {
            throw NSError(
                domain: "Spawne",
                code: 2,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "A post must contain a caption or media."
                ]
            )
        }

        try await postReference.updateData([
            "content": trimmedContent
        ])
    }

    // MARK: - Delete Subcollection Documents

    private func deleteDocuments(
        in collection: CollectionReference
    ) async throws {

        while true {

            let snapshot = try await collection
                .limit(to: 400)
                .getDocuments()

            guard !snapshot.documents.isEmpty else {
                break
            }

            let batch = db.batch()

            for document in snapshot.documents {
                batch.deleteDocument(document.reference)
            }

            try await batch.commit()
        }
    }

    // MARK: - Delete Post

    func deletePost(postId: String) async throws {

        let userId = try await currentUserID()

        let postReference = db.collection("posts").document(postId)

        // Confirm that the post exists.
        let snapshot = try await postReference.getDocument()

        guard snapshot.exists,
              let data = snapshot.data() else {
            throw NSError(
                domain: "DatabaseService",
                code: 404,
                userInfo: [
                    NSLocalizedDescriptionKey: "Post not found."
                ]
            )
        }

        // Only the original author can delete the post.
        guard data["authorId"] as? String == userId else {
            throw NSError(
                domain: "DatabaseService",
                code: 403,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "You can only delete your own posts."
                ]
            )
        }

        // Delete only the parent post.
        // Firestore does not automatically delete its subcollections.
        try await postReference.delete()
    }

    // MARK: - Fetch Current User Likes

    func fetchLikedPostIDs(
        postIDs: [String]
    ) async throws -> Set<String> {

        let userId = try await currentUserID()
        var likedIDs = Set<String>()

        for postID in postIDs {

            let document = try await db.collection("posts")
                .document(postID)
                .collection("likes")
                .document(userId)
                .getDocument()

            if document.exists {
                likedIDs.insert(postID)
            }
        }

        return likedIDs
    }

    // MARK: - Comments

    func addComment(
        postId: String,
        authorName: String,
        text: String
    ) async throws -> FeedComment {

        let userId = try await currentUserID()

        let trimmedText = text.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !trimmedText.isEmpty else {
            throw NSError(
                domain: "Spawne",
                code: 3,
                userInfo: [
                    NSLocalizedDescriptionKey: "Comment cannot be empty."
                ]
            )
        }

        let comment: [String: Any] = [
            "authorId": userId,
            "authorName": authorName,
            "text": trimmedText,
            "createdAt": FieldValue.serverTimestamp()
        ]

        let reference = try await db.collection("posts")
            .document(postId)
            .collection("comments")
            .addDocument(data: comment)

        return FeedComment(
            id: reference.documentID,
            authorName: authorName,
            text: trimmedText,
            authorID: userId
        )
    }

    // MARK: - Delete Comment

    func deleteComment(
        postId: String,
        commentId: String
    ) async throws {

        _ = try await currentUserID()

        try await db.collection("posts")
            .document(postId)
            .collection("comments")
            .document(commentId)
            .delete()
    }

    // MARK: - Likes

    func toggleLike(
        postId: String,
        isLiked: Bool
    ) async throws {

        let userId = try await currentUserID()

        let likeRef = db.collection("posts")
            .document(postId)
            .collection("likes")
            .document(userId)

        if isLiked {
            try await likeRef.delete()
        } else {
            try await likeRef.setData([
                "userId": userId,
                "createdAt": FieldValue.serverTimestamp()
            ])
        }
    }
}
