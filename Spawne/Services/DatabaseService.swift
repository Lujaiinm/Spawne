import SwiftUI
import Foundation
import FirebaseFirestore
import FirebaseAuth

@MainActor
final class DatabaseService {

    static let shared = DatabaseService()
    private let db = Firestore.firestore()

    private init() {}

    // MARK: - Authentication

    private func currentUserID() async throws -> String {
        try await AuthService.shared.signInIfNeeded()
    }

    // MARK: - Create Post

    func createPost(
        authorName: String,
        content: String,
        game: String
    ) async throws {

        let userId = try await currentUserID()
        let trimmedContent = content.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedContent.isEmpty else {
            throw NSError(
                domain: "Spawne",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Post cannot be empty."]
            )
        }

        let post: [String: Any] = [
            "authorId": userId,
            "authorName": authorName,
            "content": trimmedContent,
            "game": game,
            "createdAt": FieldValue.serverTimestamp()
        ]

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
                let content = data["content"] as? String,
                let game = data["game"] as? String
            else {
                continue
            }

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
                $0.data()["text"] as? String
            }

            let post = FeedPost(
                firestoreID: document.documentID,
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
                isFollowing: false
            )

            result.append(post)
        }

        return result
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

    // MARK: - Fetch Current User Bookmarks

    func fetchBookmarkedPostIDs(
        postIDs: [String]
    ) async throws -> Set<String> {

        let userId = try await currentUserID()
        var bookmarkedIDs = Set<String>()

        for postID in postIDs {

            let document = try await db.collection("posts")
                .document(postID)
                .collection("bookmarks")
                .document(userId)
                .getDocument()

            if document.exists {
                bookmarkedIDs.insert(postID)
            }
        }

        return bookmarkedIDs
    }

    // MARK: - Comments

    func addComment(
        postId: String,
        authorName: String,
        text: String
    ) async throws {

        let userId = try await currentUserID()
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedText.isEmpty else { return }

        let comment: [String: Any] = [
            "authorId": userId,
            "authorName": authorName,
            "text": trimmedText,
            "createdAt": FieldValue.serverTimestamp()
        ]

        try await db.collection("posts")
            .document(postId)
            .collection("comments")
            .addDocument(data: comment)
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

    // MARK: - Bookmarks

    func toggleBookmark(
        postId: String,
        isBookmarked: Bool
    ) async throws {

        let userId = try await currentUserID()

        let bookmarkRef = db.collection("posts")
            .document(postId)
            .collection("bookmarks")
            .document(userId)

        if isBookmarked {
            try await bookmarkRef.delete()
        } else {
            try await bookmarkRef.setData([
                "userId": userId,
                "createdAt": FieldValue.serverTimestamp()
            ])
        }
    }
}
