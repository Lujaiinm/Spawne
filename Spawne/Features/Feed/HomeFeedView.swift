
import SwiftUI
import AVKit
import UIKit

// MARK: - Feed Comment Model

struct FeedComment: Identifiable {
    let id: String
    let authorName: String
    let authorID: String?
    let text: String

    init(
        id: String = UUID().uuidString,
        authorName: String,
        text: String,
        authorID: String? = nil
    ) {
        self.id = id
        self.authorName = authorName
        self.text = text
        self.authorID = authorID
    }
}

struct HomeFeedView: View {

    @Binding var requestedPostID: String?

    init(requestedPostID: Binding<String?> = .constant(nil)) {
        self._requestedPostID = requestedPostID
    
    }

    @State private var showCreatePost = false
    @State private var selectedFilter = "For You"
    @State private var searchText = ""
    @State private var likedPosts: Set<UUID> = []
    @State private var selectedPostID: SelectedPost?
    @State private var posts = FeedPost.samples
    @State private var isLoading = false
    @State private var feedError: String?
    @State private var featuredTournament: TournamentModel?
    @State private var tournamentsLoaded = false

    @State private var currentUserID: String?
    @State private var editingPost: FeedPost?
    @State private var postToDelete: FeedPost?
    @State private var showDeleteConfirmation = false

    // Following filter
    @State private var followingUserIDs: Set<String> = []
    @State private var isLoadingFollowing = false
    @State private var followingError: String?

    // Game filter
    @State private var showGameFilters = false
    @State private var selectedGames: Set<String> = []
    @State private var selectedContentType = "All"

    @State private var likeCounts: [UUID: Int] = [:]
    @State private var processingLikePostIDs: Set<UUID> = []

    @State private var stories: [FeedStory] = []
    @State private var showCreateStory = false
    @State private var selectedStory: FeedStory?
    @State private var storyError: String?

    // Shared posts
    @State private var postToShare: FeedPost?
    @State private var sharedPostToOpen: FeedPost?
    @State private var sharedPostOpenError: String?

    private var purple: Color { PT.accent }
    private var mint: Color { PT.highlight }
    private var background: Color { PT.bg }
    private var cardColor: Color { PT.card }

    // MARK: - Filtering and Sorting

    private var filteredPosts: [FeedPost] {

        let filtered = posts.filter { post in

            let trimmedSearch = searchText.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            let matchesSearch =
                trimmedSearch.isEmpty ||
                post.author.localizedCaseInsensitiveContains(trimmedSearch) ||
                post.game.localizedCaseInsensitiveContains(trimmedSearch) ||
                post.content.localizedCaseInsensitiveContains(trimmedSearch)

            let matchesFollowing =
                selectedFilter != "Following" ||
                (post.authorId.map {
                    followingUserIDs.contains($0)
                } ?? false)

            let matchesGame =
                selectedGames.isEmpty ||
                selectedGames.contains {
                    $0.caseInsensitiveCompare(post.game) == .orderedSame
                }

            let normalizedMediaType = (post.mediaType ?? "").lowercased()
            let matchesContentType: Bool

            switch selectedContentType {
            case "Photos":
                matchesContentType = normalizedMediaType == "image"
            case "Videos":
                matchesContentType = normalizedMediaType == "video"
            case "Text":
                matchesContentType = normalizedMediaType.isEmpty
            default:
                matchesContentType = true
            }

            return matchesSearch && matchesFollowing && matchesGame && matchesContentType
        }

        switch selectedFilter {

        case "Latest":
            return filtered.sorted {
                $0.createdAt > $1.createdAt
            }

        case "Most Liked":
            return filtered.sorted {
                (likeCounts[$0.id] ?? $0.likes) >
                (likeCounts[$1.id] ?? $1.likes)
            }

        case "For You":
            return filtered.sorted { first, second in
                let firstScore = recommendationScore(for: first)
                let secondScore = recommendationScore(for: second)

                if firstScore == secondScore {
                    return first.createdAt > second.createdAt
                }

                return firstScore > secondScore
            }

        default:
            return filtered.sorted { $0.createdAt > $1.createdAt }
        }
    }

    // A lightweight feed ranking based only on data already available locally.
    // It does not hide posts; it only changes their order in the For You feed.
    private func recommendationScore(for post: FeedPost) -> Double {
        let likes = likeCounts[post.id] ?? post.likes
        let comments = post.comments.count
        let isFromFollowedPlayer = post.authorId.map {
            followingUserIDs.contains($0)
        } ?? false

        let ageInHours = max(
            0,
            Date().timeIntervalSince(post.createdAt) / 3_600
        )
        let freshnessScore = max(0, 24 - ageInHours) / 24 * 4
        let engagementScore = min(Double(likes), 50) * 0.12
            + min(Double(comments), 20) * 0.2
        let followingScore = isFromFollowedPlayer ? 3.0 : 0.0

        return freshnessScore + engagementScore + followingScore
    }

    private var availableGames: [String] {
        Array(
            Set(
                posts.map {
                    $0.game.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    )
                }
                .filter { !$0.isEmpty }
            )
        ).sorted()
    }

    private var latestStoriesByAuthor: [FeedStory] {
        let grouped = Dictionary(grouping: stories, by: \.authorId)
        return grouped.values.compactMap { userStories in
            userStories.max { $0.createdAt < $1.createdAt }
        }.sorted { $0.createdAt > $1.createdAt }
    }

    private var myStory: FeedStory? {
        guard let currentUserID else { return nil }
        return latestStoriesByAuthor.first { $0.authorId == currentUserID }
    }

    private var otherStories: [FeedStory] {
        latestStoriesByAuthor.filter { $0.authorId != currentUserID }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                background.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        header
                        searchBar
                        storiesSection
                        createPostButton
                        tournamentCard
                        feedHeader

                        if let feedError {
                            Text(feedError)
                                .font(.system(size: 11))
                                .foregroundColor(.red)
                        }

                        if selectedFilter == "Following" && isLoadingFollowing {
                            ProgressView("Loading following feed...")
                                .tint(mint)
                                .frame(maxWidth: .infinity)
                                .padding()

                        } else if selectedFilter == "Following",
                                  followingError != nil {

                            Text("Couldn't load your following list. Please try again.")
                                .font(.system(size: 12))
                                .foregroundColor(.red)
                                .frame(maxWidth: .infinity)
                                .padding()

                        } else {

                            if isLoading {
                                ProgressView()
                                    .tint(mint)
                                    .frame(maxWidth: .infinity)
                                    .padding()
                            }

                            ForEach(filteredPosts) { post in
                                postCard(post)
                            }

                            if filteredPosts.isEmpty && !isLoading {
                                emptySearch
                            }
                        }

                        footer
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                    .padding(.bottom, 30)
                }
            }
            .toolbar(.hidden, for: .navigationBar)

            .onChange(of: requestedPostID) { _, newValue in
                guard let postId = newValue,
                      !postId.isEmpty else {
                    return
                }

                requestedPostID = nil

                Task {
                    await openSharedPost(postId)
                }
            }

            .task {
                await loadPosts()
            }
            .task {
                await watchTournamentCard()
            }
            .refreshable {
                await loadPosts()
            }

            .sheet(isPresented: $showCreatePost) {
                CreatePostView(availableGames: availableGames) { content, game, mediaURL, mediaType in
                    await publishPost(
                        content: content,
                        game: game,
                        mediaURL: mediaURL,
                        mediaType: mediaType
                    )
                }
            }

            .sheet(item: $selectedPostID) { selected in
                if let index = posts.firstIndex(where: {
                    $0.id == selected.id
                }) {
                    CommentsSheet(
                        post: posts[index],
                        currentUserID: currentUserID ?? "",
                        onAdd: { newComment in
                            await addComment(newComment, to: posts[index])
                        },
                        onDelete: { comment in
                            await deleteComment(comment, from: posts[index])
                        }
                    )
                }
            }

            .sheet(item: $editingPost) { post in
                EditPostSheet(post: post) { newContent in
                    await updatePost(newContent, for: post)
                }
            }

            .sheet(isPresented: $showGameFilters) {
                GameFilterSheet(
                    games: availableGames,
                    selectedGames: $selectedGames,
                    selectedContentType: $selectedContentType
                )
            }

            .sheet(isPresented: $showCreateStory) {
                CreateStoryView {
                    await loadStories()
                }
            }

            .sheet(item: $selectedStory) { story in
                StoryViewerView(
                    stories: stories,
                    initialStory: story,
                    currentUserID: currentUserID ?? ""
                ) {
                    await loadStories()
                }
            }

            // Share post with another Spawne player
            .sheet(item: $postToShare) { post in
                SharePostSheet(post: post)
            }

            // Open the original shared post
            .sheet(item: $sharedPostToOpen) { post in
                NavigationStack {
                    ScrollView {
                        postCard(post)
                            .padding(18)
                    }
                    .background(background.ignoresSafeArea())
                    .navigationTitle("Shared Post")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") {
                                sharedPostToOpen = nil
                            }
                            .foregroundColor(mint)
                        }
                    }
                }
            }

            .alert(
                "Post Unavailable",
                isPresented: Binding(
                    get: { sharedPostOpenError != nil },
                    set: {
                        if !$0 {
                            sharedPostOpenError = nil
                        }
                    }
                )
            ) {
                Button("OK", role: .cancel) {
                    sharedPostOpenError = nil
                }
            } message: {
                Text(
                    sharedPostOpenError ??
                    "This post is no longer available."
                )
            }

            .confirmationDialog(
                "Delete Post?",
                isPresented: $showDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    Task {
                        await deleteSelectedPost()
                    }
                }

                Button("Cancel", role: .cancel) {
                    postToDelete = nil
                }
            } message: {
                Text("Are you sure you want to delete this post? This action cannot be undone.")
            }
        }
    }

    // MARK: - Current User Display Name

    @MainActor
    private func getCurrentDisplayName() async throws -> String {
        let profile = try await ProfileAndTournamentService.shared.loadProfile()

        let displayName = profile.displayName.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        if !displayName.isEmpty {
            return displayName
        }

        let gamertag = profile.gamertag.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        if !gamertag.isEmpty {
            return gamertag
        }

        return "Player"
    }

    // MARK: - Firebase

    @MainActor
    private func loadPosts() async {
        isLoading = true
        isLoadingFollowing = true
        feedError = nil
        followingError = nil

        do {
            let userID = try await DatabaseService.shared.getCurrentUserID()
            currentUserID = userID

            let fetchedPosts = try await DatabaseService.shared.fetchPosts()
            posts = fetchedPosts

            likeCounts = Dictionary(
                uniqueKeysWithValues: fetchedPosts.map {
                    ($0.id, $0.likes)
                }
            )

            await loadStories()

            do {
                followingUserIDs = try await DatabaseService.shared
                    .fetchFollowingUserIDs(userID: userID)
            } catch {
                followingUserIDs = []
                followingError = error.localizedDescription
                print("Error loading following users: \(error.localizedDescription)")
            }

            isLoadingFollowing = false

            let postIDs = fetchedPosts.compactMap {
                $0.firestoreID
            }

            let likedIDs = try await DatabaseService.shared
                .fetchLikedPostIDs(postIDs: postIDs)

            likedPosts = Set(
                fetchedPosts.compactMap { post in
                    guard let id = post.firestoreID,
                          likedIDs.contains(id) else {
                        return nil
                    }

                    return post.id
                }
            )

        } catch {
            feedError = "Couldn't load posts. Please try again."
            followingError = error.localizedDescription
            isLoadingFollowing = false
            print("Error loading posts: \(error.localizedDescription)")
        }

        isLoading = false
    }

    // MARK: - Open Shared Post

    @MainActor
    private func openSharedPost(_ postId: String) async {
        do {
            let post = try await DatabaseService.shared.fetchPost(
                postId: postId
            )

            sharedPostToOpen = post

        } catch {
            sharedPostOpenError =
                "This post may have been deleted or is no longer available."

            print(
                "Error opening shared post: \(error.localizedDescription)"
            )
        }
    }

    @MainActor
    private func loadStories() async {
        do {
            stories = try await DatabaseService.shared.fetchStories()
            storyError = nil
        } catch {
            storyError = "Couldn't load stories."
            print("Error loading stories: \(error.localizedDescription)")
        }
    }

    @MainActor
    private func publishPost(
        content: String,
        game: String,
        mediaURL: String?,
        mediaType: String?
    ) async -> Bool {
        do {
            let displayName = try await getCurrentDisplayName()

            try await DatabaseService.shared.createPost(
                authorName: displayName,
                content: content,
                game: game,
                mediaURL: mediaURL,
                mediaType: mediaType
            )

            await loadPosts()
            return true

        } catch {
            feedError = "Couldn't publish your post."
            print("Error creating post: \(error.localizedDescription)")
            return false
        }
    }

    // MARK: - Edit Post

    @MainActor
    private func updatePost(
        _ newContent: String,
        for post: FeedPost
    ) async -> Bool {

        guard let firestoreID = post.firestoreID else {
            feedError = "This post cannot be edited."
            return false
        }

        do {
            try await DatabaseService.shared.updatePost(
                postId: firestoreID,
                content: newContent
            )

            await loadPosts()
            return true

        } catch {
            feedError = "Couldn't update your post."
            print("Error updating post: \(error.localizedDescription)")
            return false
        }
    }

    // MARK: - Delete Post

    @MainActor
    private func deleteSelectedPost() async {

        guard let post = postToDelete,
              let firestoreID = post.firestoreID else {
            postToDelete = nil
            return
        }

        do {
            try await DatabaseService.shared.deletePost(
                postId: firestoreID
            )

            // Remove the deleted post locally instead of reloading the entire feed.
            // This keeps the current ScrollView position unchanged.
            posts.removeAll { $0.id == post.id }
            likedPosts.remove(post.id)
            likeCounts.removeValue(forKey: post.id)

            postToDelete = nil

        } catch {
            feedError = "Couldn't delete your post."
            print("Error deleting post: \(error.localizedDescription)")
            postToDelete = nil
        }
    }

    // MARK: - Comments

    @MainActor
    private func addComment(
        _ comment: String,
        to post: FeedPost
    ) async -> FeedComment? {

        let trimmedComment = comment.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !trimmedComment.isEmpty else { return nil }

        guard let firestoreID = post.firestoreID else {
            feedError = "This sample post cannot receive saved comments."
            return nil
        }

        do {
            let displayName = try await getCurrentDisplayName()

            let newComment = try await DatabaseService.shared.addComment(
                postId: firestoreID,
                authorName: displayName,
                text: trimmedComment
            )

            if let index = posts.firstIndex(where: {
                $0.id == post.id
            }) {
                posts[index].comments.append(newComment)
            }

            feedError = nil
            return newComment

        } catch {
            feedError = "Couldn't add your comment."
            print("Error adding comment: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Delete Comment

    @MainActor
    private func deleteComment(
        _ comment: FeedComment,
        from post: FeedPost
    ) async -> Bool {

        guard let firestoreID = post.firestoreID,
              let currentUserID,
              comment.authorID == currentUserID else {
            return false
        }

        do {
            try await DatabaseService.shared.deleteComment(
                postId: firestoreID,
                commentId: comment.id
            )

            if let index = posts.firstIndex(where: {
                $0.id == post.id
            }) {
                posts[index].comments.removeAll {
                    $0.id == comment.id
                }
            }

            return true

        } catch {
            print("Error deleting comment: \(error.localizedDescription)")
            return false
        }
    }

    // MARK: - Like

    @MainActor
    private func toggleLike(for post: FeedPost) {
        guard let firestoreID = post.firestoreID else { return }
        guard !processingLikePostIDs.contains(post.id) else { return }

        let wasLiked = likedPosts.contains(post.id)
        let previousCount = likeCounts[post.id] ?? post.likes

        processingLikePostIDs.insert(post.id)

        if wasLiked {
            likedPosts.remove(post.id)
            likeCounts[post.id] = max(0, previousCount - 1)
        } else {
            likedPosts.insert(post.id)
            likeCounts[post.id] = previousCount + 1
        }

        Task { @MainActor in
            do {
                try await DatabaseService.shared.toggleLike(
                    postId: firestoreID,
                    isLiked: wasLiked
                )
            } catch {
                if wasLiked {
                    likedPosts.insert(post.id)
                } else {
                    likedPosts.remove(post.id)
                }

                likeCounts[post.id] = previousCount
                feedError = "Couldn't update like."
                print(error.localizedDescription)
            }

            processingLikePostIDs.remove(post.id)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("SPAWNE")
                    .font(.system(size: 12, weight: .black))
                    .tracking(3)
                    .foregroundColor(mint)

                Text("Your gaming world")
                    .font(.system(size: 25, weight: .bold))
                    .foregroundColor(PT.text)
            }

            Spacer()

            NavigationLink {
                NotificationsView()
            } label: {
                InboxBell()
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Search

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(PT.textSecondary)

            TextField(
                "Search players, games, posts...",
                text: $searchText
            )
            .font(.system(size: 13))
            .foregroundColor(PT.text)
            .tint(mint)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(PT.textSecondary)
                }
            }
        }
        .padding(14)
        .background(cardColor)
        .clipShape(RoundedRectangle(cornerRadius: 15))
    }

    // MARK: - Stories

    private var storiesSection: some View {
        VStack(alignment: .leading, spacing: 13) {
            sectionTitle(
                "Your circle",
                subtitle: "See what your friends are playing"
            )

            if let storyError {
                Text(storyError)
                    .font(.system(size: 10))
                    .foregroundColor(.red)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    myStoryItem

                    ForEach(otherStories) { story in
                        storyItem(story)
                    }
                }
            }
        }
    }

    private var myStoryItem: some View {
        VStack(spacing: 7) {
            Button {
                if let myStory {
                    selectedStory = myStory
                } else {
                    showCreateStory = true
                }
            } label: {
                ZStack(alignment: .bottomTrailing) {
                    if let myStory {
                        storyCircle(
                            mediaURL: myStory.mediaURL,
                            fallbackSymbol: "person.fill",
                            color: purple
                        )
                    } else {
                        storyFallback(
                            symbol: "person.fill",
                            color: purple
                        )
                    }

                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 19, height: 19)
                        .background(mint)
                        .clipShape(Circle())
                        .overlay(
                            Circle().stroke(background, lineWidth: 2)
                        )
                }
            }
            .buttonStyle(.plain)

            Text("Your story")
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(PT.text.opacity(0.8))
        }
        .frame(width: 65)
    }

    private func storyItem(_ story: FeedStory) -> some View {
        VStack(spacing: 7) {
            Button {
                selectedStory = story
            } label: {
                storyCircle(
                    mediaURL: story.mediaURL,
                    fallbackSymbol: "person.fill",
                    color: purple
                )
            }
            .buttonStyle(.plain)

            Text(story.authorName)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(PT.text.opacity(0.8))
                .lineLimit(1)
        }
        .frame(width: 65)
    }

    private func storyCircle(
        mediaURL: String,
        fallbackSymbol: String,
        color: Color
    ) -> some View {
        ZStack {
            Circle()
                .stroke(
                    LinearGradient(
                        colors: [purple, mint],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 2
                )
                .frame(width: 59, height: 59)

            AsyncImage(url: URL(string: mediaURL)) { phase in
                if let image = phase.image {
                    image
                        .resizable()
                        .scaledToFill()
                } else if phase.error != nil {
                    storyFallback(
                        symbol: fallbackSymbol,
                        color: color
                    )
                } else {
                    ProgressView()
                        .tint(mint)
                }
            }
            .frame(width: 51, height: 51)
            .clipShape(Circle())
        }
        .frame(width: 59, height: 59)
    }

    private func storyFallback(
        symbol: String,
        color: Color
    ) -> some View {
        Circle()
            .fill(color.opacity(0.22))
            .frame(width: 51, height: 51)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(PT.text)
            }
    }

    // MARK: - Create Post

    private var createPostButton: some View {
        Button {
            showCreatePost = true
        } label: {
            HStack(spacing: 12) {
                Circle()
                    .fill(purple.opacity(0.25))
                    .frame(width: 42, height: 42)
                    .overlay {
                        Image(systemName: "person.fill")
                            .foregroundColor(mint)
                    }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Share your gaming moment")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(PT.text)

                    Text("What's happening in your world?")
                        .font(.system(size: 11))
                        .foregroundColor(PT.textSecondary)
                }

                Spacer()

                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 25))
                    .foregroundColor(mint)
            }
            .padding(13)
            .background(cardColor)
            .clipShape(RoundedRectangle(cornerRadius: 17))
            .overlay {
                RoundedRectangle(cornerRadius: 17)
                    .stroke(PT.text.opacity(0.07), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Tournament

    private func watchTournamentCard() async {
        do {
            _ = try await AuthService.shared.signInIfNeeded()

            for try await events in ProfileAndTournamentService.shared.observeTournaments() {
                featuredTournament = TournamentModel.featured(in: events)
                tournamentsLoaded = true
            }
        } catch {
            featuredTournament = nil
        }
    }

    private var tournamentCard: some View {
        NavigationLink {
            TournamentView(initialTournamentID: featuredTournament?.id)
        } label: {
            ZStack(alignment: .leading) {
                LinearGradient(
                    colors: [
                        Color(red: 0.34, green: 0.12, blue: 0.70),
                        Color(red: 0.12, green: 0.07, blue: 0.25)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                if let cover = CloudinaryService.imageURL(
                    featuredTournament?.coverURL
                ) {
                    ProfilePhoto(url: cover.absoluteString) {
                        Color.clear
                    }
                    .accessibilityHidden(true)

                    LinearGradient(
                        colors: [
                            .black.opacity(0.78),
                            .black.opacity(0.22)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                }

                Circle()
                    .fill(
                        PT.theme.secondaryAccentColor.opacity(0.10)
                    )
                    .frame(width: 180, height: 180)
                    .offset(x: 220, y: -40)

                Image(systemName: "trophy.fill")
                    .font(.system(size: 80))
                    .foregroundColor(.white.opacity(0.09))
                    .offset(x: 240, y: 35)

                HStack {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(PT.theme.secondaryAccentColor)
                                .frame(width: 6, height: 6)

                            Text("TOURNAMENTS")
                                .font(.system(size: 9, weight: .bold))
                                .tracking(1.3)
                                .foregroundColor(
                                    PT.theme.secondaryAccentColor
                                )
                        }

                        Text(
                            featuredTournament?.title
                            ?? "Browse tournaments"
                        )
                        .font(.system(size: 23, weight: .bold))
                        .foregroundColor(.white)

                        Text(
                            featuredTournament?.scheduleLabel
                            ?? (
                                tournamentsLoaded
                                ? "See events and brackets"
                                : "Explore upcoming events"
                            )
                        )
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.75))

                        HStack(spacing: 7) {
                            Text(
                                featuredTournament == nil
                                ? "View tournaments"
                                : "View event"
                            )

                            Image(systemName: "arrow.right")
                        }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 9)
                        .background(purple.opacity(0.9))
                        .clipShape(Capsule())
                        .padding(.top, 3)
                    }

                    Spacer(minLength: 0)
                }
                .padding(18)
            }
            .frame(height: 170)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Feed Header

    private var feedHeader: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Community Feed")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(PT.text)

                    Text("Discover what's happening")
                        .font(.system(size: 11))
                        .foregroundColor(PT.textSecondary)
                }

                Spacer()

                Button {
                    showGameFilters = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 18))

                        if !selectedGames.isEmpty {
                            Text("\(selectedGames.count)")
                                .font(.system(size: 10, weight: .bold))
                        }
                    }
                    .foregroundColor(mint)
                    .padding(8)
                    .background(cardColor, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Filter posts by game")
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 9) {
                    filterButton("For You")
                    filterButton("Following")
                    filterButton("Latest")
                    filterButton("Most Liked")
                }
            }

            if !selectedGames.isEmpty || selectedContentType != "All" {
                HStack(spacing: 6) {
                    if !selectedGames.isEmpty {
                    Text("Games:")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(PT.textSecondary)

                    Text(selectedGames.sorted().joined(separator: ", "))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(mint)

                    Button {
                        selectedGames.removeAll()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(PT.textSecondary)
                    }
                    .buttonStyle(.plain)
                    }
                    if selectedContentType != "All" {
                        Text(selectedContentType)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(mint)
                        Button {
                            selectedContentType = "All"
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundColor(PT.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func filterButton(_ title: String) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                selectedFilter = title
            }
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(
                    selectedFilter == title ? .white : PT.textSecondary
                )
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background {
                    Capsule()
                        .fill(
                            selectedFilter == title ? purple : cardColor
                        )
                }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Post Card

    private func postCard(_ post: FeedPost) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                PublicPlayerProfileLink(
                    playerID: post.authorId,
                    name: post.author
                ) {
                    HStack(spacing: 10) {
                        ProfilePhoto(url: post.avatarURL) {
                            Circle()
                                .fill(post.avatarColor.opacity(0.25))
                                .overlay {
                                    Text(post.initials)
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(PT.text)
                                }
                        }
                        .frame(width: 43, height: 43)
                        .clipShape(Circle())
                        .overlay {
                            Circle()
                                .stroke(PT.text.opacity(0.10), lineWidth: 1)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Text(post.author)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(PT.text)

                                if post.verified {
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.system(size: 11))
                                        .foregroundColor(mint)
                                }
                            }

                            HStack(spacing: 6) {
                                Text(post.game)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(mint)

                                Text("·")
                                    .foregroundColor(PT.textSecondary.opacity(0.7))

                                Image(systemName: "clock")
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundColor(PT.textSecondary)

                                Text(post.displayTime)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(PT.textSecondary)
                            }
                        }
                    }
                    .contentShape(Rectangle())
                }

                Spacer()

                if post.authorId != nil,
                   post.authorId == currentUserID,
                   post.firestoreID != nil {

                    Menu {
                        Button {
                            editingPost = post
                        } label: {
                            Label("Edit Post", systemImage: "pencil")
                        }

                        Button(role: .destructive) {
                            postToDelete = post
                            showDeleteConfirmation = true
                        } label: {
                            Label("Delete Post", systemImage: "trash")
                        }

                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(PT.textSecondary)
                            .frame(width: 32, height: 36)
                            .contentShape(Rectangle())
                    }
                }
            }

            Text(post.content)
                .font(.system(size: 13))
                .foregroundColor(PT.text.opacity(0.9))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

            postMedia(post)

            HStack(spacing: 14) {
                Label("\(likeCounts[post.id] ?? post.likes)", systemImage: "heart.fill")
                    .foregroundColor(.pink.opacity(0.9))

                Label("\(post.comments.count)", systemImage: "bubble.right")
                    .foregroundColor(PT.textSecondary)

                Spacer()

                if post.mediaType == "video" {
                    Label("Video", systemImage: "play.rectangle.fill")
                        .foregroundColor(mint)
                } else if post.mediaType == "image" {
                    Label("Photo", systemImage: "photo")
                        .foregroundColor(mint)
                }
            }
            .font(.system(size: 10, weight: .semibold))

            Divider()
                .overlay(PT.text.opacity(0.08))

            HStack {
                Button {
                    toggleLike(for: post)
                } label: {
                    actionLabel(
                        icon: likedPosts.contains(post.id)
                            ? "heart.fill"
                            : "heart",
                        title: "Like",
                        color: likedPosts.contains(post.id) ? .pink : .gray
                    )
                }

                Spacer()

                Button {
                    selectedPostID = SelectedPost(id: post.id)
                } label: {
                    actionLabel(
                        icon: "bubble.right",
                        title: "Comment",
                        color: .gray
                    )
                }

                Spacer()

                Button {
                    guard post.firestoreID != nil else {
                        feedError = "This post cannot be shared."
                        return
                    }

                    postToShare = post
                } label: {
                    actionLabel(
                        icon: "paperplane",
                        title: "Share",
                        color: .gray
                    )
                }
            }
            .buttonStyle(.plain)
        }
        .padding(15)
        .background(cardColor)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .stroke(PT.text.opacity(0.07), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.12), radius: 10, x: 0, y: 5)
    }

    // MARK: - Post Media

    @ViewBuilder
    private func postMedia(_ post: FeedPost) -> some View {
        if let mediaURL = post.mediaURL,
           let url = URL(string: mediaURL) {

            if post.mediaType == "image" {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .frame(maxHeight: 350)
                            .background(.black)

                    case .failure:
                        mediaPlaceholder(post)

                    case .empty:
                        ProgressView()
                            .tint(mint)
                            .frame(maxWidth: .infinity)
                            .frame(height: 190)

                    @unknown default:
                        mediaPlaceholder(post)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 15))

            } else if post.mediaType == "video" {
                FeedVideoPlayer(url: url)
                    .id(post.id)
                    .frame(height: 230)
                    .clipShape(RoundedRectangle(cornerRadius: 15))

            } else {
                mediaPlaceholder(post)
            }

        } else {
            mediaPlaceholder(post)
        }
    }

    private func mediaPlaceholder(_ post: FeedPost) -> some View {
        ZStack {
            LinearGradient(
                colors: post.gradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(Color.white.opacity(0.08))
                .frame(width: 200, height: 200)
                .offset(x: 110, y: -60)

            Image(systemName: post.imageSymbol)
                .font(.system(size: 70, weight: .light))
                .foregroundColor(.white.opacity(0.8))

            VStack {
                Spacer()

                HStack {
                    Text(post.game.uppercased())
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1)
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.35))
                        .clipShape(Capsule())

                    Spacer()
                }
            }
            .padding(13)
        }
        .frame(height: 190)
        .clipShape(RoundedRectangle(cornerRadius: 15))
    }

    private func actionLabel(
        icon: String,
        title: String,
        color: Color
    ) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 15))

            Text(title)
                .font(.system(size: 11, weight: .medium))
        }
        .foregroundColor(color)
    }

    // MARK: - Empty Search

    private var emptySearch: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 30))
                .foregroundColor(PT.textSecondary)

            Text("No posts found")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(PT.text)

            Text("Try changing your search or filters.")
                .font(.system(size: 11))
                .foregroundColor(PT.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private var footer: some View {
        Text("You're all caught up ✨")
            .font(.system(size: 10, weight: .medium))
            .foregroundColor(PT.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
    }

    private func sectionTitle(
        _ title: String,
        subtitle: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(PT.text)

            Text(subtitle)
                .font(.system(size: 10))
                .foregroundColor(PT.textSecondary)
        }
    }
}

// MARK: - Share Post Sheet

struct SharePostSheet: View {

    let post: FeedPost

    @Environment(\.dismiss) private var dismiss

    @State private var players: [ChatMember] = []
    @State private var currentUserID: String?
    @State private var searchText = ""
    @State private var commentText = ""
    @State private var isLoading = true
    @State private var sendingPlayerID: String?
    @State private var errorMessage: String?
    @State private var showSuccessAlert = false

    private var filteredPlayers: [ChatMember] {
        let query = searchText.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !query.isEmpty else {
            return players
        }

        return players.filter {
            $0.name.localizedCaseInsensitiveContains(query) ||
            $0.handle.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PT.bg.ignoresSafeArea()

                VStack(spacing: 15) {

                    VStack(alignment: .leading, spacing: 5) {
                        Text("Share with a player")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(PT.text)

                        Text("Add a message and choose someone to send this post to.")
                            .font(.system(size: 12))
                            .foregroundColor(PT.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    TextField(
                        "Write a message (optional)...",
                        text: $commentText,
                        axis: .vertical
                    )
                    .lineLimit(2...4)
                    .padding(13)
                    .background(PT.card)
                    .clipShape(RoundedRectangle(cornerRadius: 13))
                    .foregroundColor(PT.text)
                    .tint(PT.highlight)
                    .disabled(sendingPlayerID != nil)

                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(PT.textSecondary)

                        TextField("Search players...", text: $searchText)
                            .foregroundColor(PT.text)
                            .tint(PT.highlight)
                    }
                    .padding(13)
                    .background(PT.card)
                    .clipShape(RoundedRectangle(cornerRadius: 13))

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 12))
                            .foregroundColor(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if isLoading {
                        Spacer()

                        ProgressView("Loading players...")
                            .tint(PT.highlight)

                        Spacer()

                    } else if filteredPlayers.isEmpty {
                        Spacer()

                        Text(
                            searchText.isEmpty
                            ? "No players available."
                            : "No players found."
                        )
                        .font(.system(size: 13))
                        .foregroundColor(PT.textSecondary)

                        Spacer()

                    } else {
                        List {
                            ForEach(filteredPlayers) { player in
                                Button {
                                    Task {
                                        await sendPost(to: player)
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        Circle()
                                            .fill(PT.accent.opacity(0.25))
                                            .frame(width: 43, height: 43)
                                            .overlay {
                                                Text(
                                                    String(
                                                        player.name.prefix(1)
                                                    ).uppercased()
                                                )
                                                .font(
                                                    .system(
                                                        size: 15,
                                                        weight: .bold
                                                    )
                                                )
                                                .foregroundColor(PT.text)
                                            }

                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(player.name)
                                                .font(
                                                    .system(
                                                        size: 13,
                                                        weight: .semibold
                                                    )
                                                )
                                                .foregroundColor(PT.text)

                                            if !player.handle.isEmpty {
                                                Text("@\(player.handle)")
                                                    .font(.system(size: 10))
                                                    .foregroundColor(
                                                        PT.textSecondary
                                                    )
                                            }
                                        }

                                        Spacer()

                                        if sendingPlayerID == player.id {
                                            ProgressView()
                                                .tint(PT.highlight)
                                        } else {
                                            Image(systemName: "paperplane.fill")
                                                .foregroundColor(PT.highlight)
                                        }
                                    }
                                    .padding(.vertical, 5)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(sendingPlayerID != nil)
                                .listRowBackground(PT.card)
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                    }
                }
                .padding(18)
            }
            .navigationTitle("Share Post")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundColor(PT.highlight)
                    .disabled(sendingPlayerID != nil)
                }
            }
            .task {
                await loadPlayers()
            }
            .alert("Post shared successfully!", isPresented: $showSuccessAlert) {
                Button("OK") {
                    dismiss()
                }
            } message: {
                Text("Your post has been sent.")
            }
        }
    }

    @MainActor
    private func loadPlayers() async {
        isLoading = true
        errorMessage = nil

        do {
            let uid = try await AuthService.shared.signInIfNeeded()
            currentUserID = uid

            players = try await ChatService.shared.listPlayers(
                excluding: uid
            )

        } catch {
            errorMessage = "Couldn't load players. Please try again."

            print(
                "Error loading share players: \(error.localizedDescription)"
            )
        }

        isLoading = false
    }

    @MainActor
    private func sendPost(to player: ChatMember) async {
        guard let postId = post.firestoreID,
              let uid = currentUserID,
              sendingPlayerID == nil else {
            return
        }

        sendingPlayerID = player.id
        errorMessage = nil

        do {
            let chat = try await ChatService.shared.startChat(
                userId: uid,
                players: [player],
                groupName: nil
            )

            let preview = SharedPostPreview(
                postId: postId,
                authorName: post.author,
                content: post.content,
                game: post.game,
                mediaURL: post.mediaURL,
                mediaType: post.mediaType
            )

            try await ChatService.shared.sendSharedPost(
                preview,
                in: chat,
                from: uid,
                comment: commentText.trimmingCharacters(
                    in: .whitespacesAndNewlines
                )
            )

            sendingPlayerID = nil
            showSuccessAlert = true

        } catch {
            errorMessage = "Couldn't share this post. Please try again."

            print(
                "Error sharing post: \(error.localizedDescription)"
            )

            sendingPlayerID = nil
        }
    }
}

// MARK: - Game Filter Sheet

struct GameFilterSheet: View {

    let games: [String]
    @Binding var selectedGames: Set<String>
    @Binding var selectedContentType: String

    @Environment(\.dismiss) private var dismiss

    private var mint: Color { PT.highlight }
    private var background: Color { PT.bg }
    private var cardColor: Color { PT.card }

    var body: some View {
        NavigationStack {
            ZStack {
                background.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 15) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Customize your feed")
                            .font(.system(size: 21, weight: .bold))
                            .foregroundColor(PT.text)

                        Text("Filter posts by content type and game.")
                            .font(.system(size: 12))
                            .foregroundColor(PT.textSecondary)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 15)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Content type")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(PT.text)
                            .padding(.horizontal, 18)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(["All", "Photos", "Videos", "Text"], id: \.self) { type in
                                    Button {
                                        selectedContentType = type
                                    } label: {
                                        Text(type)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(selectedContentType == type ? .white : PT.textSecondary)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 9)
                                            .background(
                                                Capsule().fill(selectedContentType == type ? mint : cardColor)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 18)
                        }
                    }

                    Text("Games")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(PT.text)
                        .padding(.horizontal, 18)

                    if games.isEmpty {
                        Text("No games available yet.")
                            .font(.system(size: 13))
                            .foregroundColor(PT.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 35)

                    } else {
                        List {
                            ForEach(games, id: \.self) { game in
                                Button {
                                    toggleGame(game)
                                } label: {
                                    HStack {
                                        Image(systemName: "gamecontroller.fill")
                                            .foregroundColor(mint)

                                        Text(game)
                                            .foregroundColor(PT.text)

                                        Spacer()

                                        Image(
                                            systemName: selectedGames.contains(game)
                                                ? "checkmark.circle.fill"
                                                : "circle"
                                        )
                                        .foregroundColor(
                                            selectedGames.contains(game)
                                                ? mint
                                                : .gray
                                        )
                                    }
                                    .padding(.vertical, 5)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .listRowBackground(cardColor)
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                    }

                    Spacer(minLength: 0)

                    HStack(spacing: 12) {
                        Button("Clear all") {
                            selectedGames.removeAll()
                            selectedContentType = "All"
                        }
                        .foregroundColor(PT.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(13)
                        .background(cardColor)
                        .clipShape(Capsule())

                        Button("Done") {
                            dismiss()
                        }
                        .fontWeight(.bold)
                        .foregroundColor(PT.onHighlight)
                        .frame(maxWidth: .infinity)
                        .padding(13)
                        .background(mint)
                        .clipShape(Capsule())
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 15)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundColor(mint)
                }
            }
        }
    }

    private func toggleGame(_ game: String) {
        if selectedGames.contains(game) {
            selectedGames.remove(game)
        } else {
            selectedGames.insert(game)
        }
    }
}

// MARK: - Edit Post Sheet

struct EditPostSheet: View {

    let post: FeedPost
    let onSave: (String) async -> Bool

    @Environment(\.dismiss) private var dismiss

    @State private var editedContent: String
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var mint: Color { PT.highlight }
    private var background: Color { PT.bg }

    init(
        post: FeedPost,
        onSave: @escaping (String) async -> Bool
    ) {
        self.post = post
        self.onSave = onSave
        _editedContent = State(initialValue: post.content)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                background.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 15) {
                    Text("Edit your post")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(PT.text)

                    TextEditor(text: $editedContent)
                        .scrollContentBackground(.hidden)
                        .font(.system(size: 14))
                        .foregroundColor(PT.text)
                        .tint(mint)
                        .padding(10)
                        .frame(minHeight: 180)
                        .background(PT.text.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 14))

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 12))
                            .foregroundColor(.red)
                    }

                    Text("Your attached photo or video will stay on the post.")
                        .font(.system(size: 11))
                        .foregroundColor(PT.textSecondary)

                    Spacer()
                }
                .padding(20)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundColor(PT.textSecondary)
                    .disabled(isSaving)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task {
                            await savePost()
                        }
                    } label: {
                        if isSaving {
                            ProgressView()
                                .tint(mint)
                        } else {
                            Text("Save")
                                .fontWeight(.bold)
                                .foregroundColor(mint)
                        }
                    }
                    .disabled(
                        editedContent.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        ).isEmpty || isSaving
                    )
                }
            }
            .toolbarTitleDisplayMode(.inline)
        }
    }

    @MainActor
    private func savePost() async {
        let trimmed = editedContent.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !trimmed.isEmpty else {
            errorMessage = "Post cannot be empty."
            return
        }

        isSaving = true
        errorMessage = nil

        let success = await onSave(trimmed)

        isSaving = false

        if success {
            dismiss()
        } else {
            errorMessage = "Couldn't save your changes. Please try again."
        }
    }
}

// MARK: - Selected Post

struct SelectedPost: Identifiable {
    let id: UUID
}

// MARK: - Feed Post Model

struct FeedPost: Identifiable {
    let id: UUID
    var firestoreID: String?
    var authorId: String?
    var avatarURL: String?

    let author: String
    let initials: String
    let game: String
    let time: String
    let content: String
    let likes: Int
    var comments: [FeedComment]
    let imageSymbol: String
    let avatarColor: Color
    let gradientColors: [Color]
    let verified: Bool
    let isFollowing: Bool

    let mediaURL: String?
    let mediaType: String?
    let createdAt: Date

    var displayTime: String {
        guard createdAt.timeIntervalSince1970 > 0 else {
            return time
        }

        return createdAt.shortTimeAgo
    }

    init(
        id: UUID = UUID(),
        firestoreID: String? = nil,
        authorId: String? = nil,
        avatarURL: String? = nil,
        author: String,
        initials: String,
        game: String,
        time: String,
        content: String,
        likes: Int,
        comments: [FeedComment],
        imageSymbol: String,
        avatarColor: Color,
        gradientColors: [Color],
        verified: Bool,
        isFollowing: Bool,
        mediaURL: String? = nil,
        mediaType: String? = nil,
        createdAt: Date = .distantPast
    ) {
        self.id = id
        self.firestoreID = firestoreID
        self.authorId = authorId
        self.avatarURL = avatarURL
        self.author = author
        self.initials = initials
        self.game = game
        self.time = time
        self.content = content
        self.likes = likes
        self.comments = comments
        self.imageSymbol = imageSymbol
        self.avatarColor = avatarColor
        self.gradientColors = gradientColors
        self.verified = verified
        self.isFollowing = isFollowing
        self.mediaURL = mediaURL
        self.mediaType = mediaType
        self.createdAt = createdAt
    }

    // MARK: - Sample Posts

    static let samples: [FeedPost] = [
        FeedPost(
            author: "Lujain",
            initials: "LJ",
            game: "Valorant",
            time: "12 min ago",
            content: "That last round was INSANE! We really pulled it off 🔥",
            likes: 128,
            comments: [
                FeedComment(authorName: "Noor", text: "That clutch was crazy!"),
                FeedComment(authorName: "Ahmed", text: "GG team!")
            ],
            imageSymbol: "target",
            avatarColor: .purple,
            gradientColors: [
                Color(red: 0.45, green: 0.12, blue: 0.65),
                Color(red: 0.12, green: 0.08, blue: 0.25)
            ],
            verified: true,
            isFollowing: true
        ),

        FeedPost(
            author: "Noor",
            initials: "N",
            game: "Fortnite",
            time: "35 min ago",
            content: "Finally reached a new rank! The grind was worth it 🎮",
            likes: 86,
            comments: [
                FeedComment(authorName: "Lujain", text: "Congrats!!")
            ],
            imageSymbol: "crown.fill",
            avatarColor: .blue,
            gradientColors: [
                Color(red: 0.10, green: 0.32, blue: 0.65),
                Color(red: 0.05, green: 0.12, blue: 0.30)
            ],
            verified: false,
            isFollowing: true
        ),

        FeedPost(
            author: "Ahmed",
            initials: "AH",
            game: "Call of Duty",
            time: "1 hour ago",
            content: "Squad night hits different. Who's playing tonight?",
            likes: 54,
            comments: [
                FeedComment(authorName: "Ali", text: "I'm in!"),
                FeedComment(authorName: "Sara", text: "Let's go 🔥")
            ],
            imageSymbol: "bolt.fill",
            avatarColor: .orange,
            gradientColors: [
                Color(red: 0.55, green: 0.25, blue: 0.10),
                Color(red: 0.20, green: 0.08, blue: 0.06)
            ],
            verified: false,
            isFollowing: false
        )
    ]
}

// MARK: - Comments Sheet

struct CommentsSheet: View {

    let post: FeedPost
    let currentUserID: String
    let onAdd: (String) async -> FeedComment?
    let onDelete: (FeedComment) async -> Bool

    @Environment(\.dismiss) private var dismiss

    @State private var commentText = ""
    @State private var comments: [FeedComment]
    @State private var isSending = false
    @State private var errorMessage: String?

    @State private var commentToDelete: FeedComment?
    @State private var showDeleteConfirmation = false
    @State private var isDeleting = false

    private var background: Color { PT.bg }
    private var mint: Color { PT.highlight }

    init(
        post: FeedPost,
        currentUserID: String,
        onAdd: @escaping (String) async -> FeedComment?,
        onDelete: @escaping (FeedComment) async -> Bool
    ) {
        self.post = post
        self.currentUserID = currentUserID
        self.onAdd = onAdd
        self.onDelete = onDelete
        _comments = State(initialValue: post.comments)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                background.ignoresSafeArea()

                VStack {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            Text(post.content)
                                .font(.system(size: 13))
                                .foregroundColor(PT.text)
                                .padding(.vertical, 8)

                            Divider()
                                .overlay(PT.text.opacity(0.1))

                            if comments.isEmpty {
                                Text("No comments yet. Be the first to comment!")
                                    .font(.system(size: 12))
                                    .foregroundColor(PT.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.top, 30)
                            } else {
                                ForEach(comments) { comment in
                                    HStack(alignment: .top, spacing: 10) {
                                        Circle()
                                            .fill(Color.purple.opacity(0.3))
                                            .frame(width: 34, height: 34)
                                            .overlay {
                                                Text(
                                                    String(
                                                        comment.authorName.prefix(1)
                                                    ).uppercased()
                                                )
                                                .font(.system(size: 13, weight: .bold))
                                                .foregroundColor(PT.text)
                                            }

                                        VStack(alignment: .leading, spacing: 5) {
                                            PublicPlayerProfileLink(
                                                playerID: comment.authorID,
                                                name: comment.authorName
                                            ) {
                                                Text(comment.authorName)
                                                    .font(.system(size: 12, weight: .bold))
                                                    .foregroundColor(mint)
                                            }

                                            Text(comment.text)
                                                .font(.system(size: 12))
                                                .foregroundColor(PT.text)
                                        }

                                        Spacer()

                                        if !currentUserID.isEmpty,
                                           comment.authorID == currentUserID {

                                            Button {
                                                commentToDelete = comment
                                                showDeleteConfirmation = true
                                            } label: {
                                                Image(systemName: "trash")
                                                    .font(.system(size: 13))
                                                    .foregroundColor(.red)
                                                    .padding(8)
                                                    .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)
                                            .disabled(isDeleting)
                                            .accessibilityLabel("Delete comment")
                                        }
                                    }
                                    .padding(12)
                                    .background(PT.text.opacity(0.04))
                                    .clipShape(RoundedRectangle(cornerRadius: 13))
                                }
                            }

                            if let errorMessage {
                                Text(errorMessage)
                                    .font(.system(size: 11))
                                    .foregroundColor(.red)
                            }
                        }
                        .padding(18)
                    }

                    HStack(spacing: 10) {
                        TextField("Write a comment...", text: $commentText)
                            .font(.system(size: 13))
                            .foregroundColor(PT.text)
                            .padding(13)
                            .background(PT.text.opacity(0.07))
                            .clipShape(Capsule())

                        Button {
                            Task {
                                await sendComment()
                            }
                        } label: {
                            Group {
                                if isSending {
                                    ProgressView()
                                        .tint(PT.onHighlight)
                                } else {
                                    Image(systemName: "paperplane.fill")
                                        .font(.system(size: 17))
                                }
                            }
                            .foregroundColor(PT.onHighlight)
                            .frame(width: 44, height: 44)
                            .background(mint)
                            .clipShape(Circle())
                        }
                        .disabled(
                            commentText.trimmingCharacters(
                                in: .whitespacesAndNewlines
                            ).isEmpty || isSending
                        )
                    }
                    .padding(15)
                }
            }
            .navigationTitle("Comments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundColor(mint)
                }
            }
            .alert(
                "Delete Comment?",
                isPresented: $showDeleteConfirmation
            ) {
                Button("Delete", role: .destructive) {
                    Task {
                        await confirmDelete()
                    }
                }
                .disabled(isDeleting)

                Button("Cancel", role: .cancel) {
                    commentToDelete = nil
                }
            } message: {
                Text("Are you sure you want to delete this comment?")
            }
        }
    }

    @MainActor
    private func sendComment() async {
        let trimmed = commentText.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !trimmed.isEmpty else { return }

        isSending = true
        errorMessage = nil

        let newComment = await onAdd(trimmed)

        if let newComment {
            comments.append(newComment)
            commentText = ""
        } else {
            errorMessage = "Couldn't add your comment. Please try again."
        }

        isSending = false
    }

    @MainActor
    private func confirmDelete() async {
        guard let comment = commentToDelete,
              comment.authorID == currentUserID,
              !isDeleting else {
            return
        }

        isDeleting = true
        errorMessage = nil

        let success = await onDelete(comment)

        if success {
            comments.removeAll {
                $0.id == comment.id
            }
            commentToDelete = nil
        } else {
            errorMessage = "Couldn't delete your comment. Please try again."
        }

        isDeleting = false
    }
}

// MARK: - Preview

#Preview {
    HomeFeedView()
        .preferredColorScheme(.dark)
}

// MARK: - AVPlayer Layer View

private final class FeedPlayerLayerUIView: UIView {
    override class var layerClass: AnyClass {
        AVPlayerLayer.self
    }

    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }
}

private struct FeedPlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> FeedPlayerLayerUIView {
        let view = FeedPlayerLayerUIView()
        view.backgroundColor = .black
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        return view
    }

    func updateUIView(
        _ uiView: FeedPlayerLayerUIView,
        context: Context
    ) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
    }
}

// MARK: - Feed Video Playback Coordinator

@MainActor
private enum FeedVideoPlaybackCoordinator {
    private(set) static var activePlayer: AVPlayer?

    static func activate(_ player: AVPlayer) {
        if let current = activePlayer, current !== player {
            current.pause()
        }

        activePlayer = player
    }

    static func deactivate(_ player: AVPlayer) {
        player.pause()

        // Do not clear a newer player's ownership when an older view disappears.
        if activePlayer === player {
            activePlayer = nil
        }
    }
}

// MARK: - Feed Video Player

private struct FeedVideoPlayer: View {
    let url: URL

    @State private var player: AVPlayer
    @State private var isMuted = true
    @State private var isPlaying = true
    @State private var isSeeking = false
    @State private var seekValue: Double = 0

    init(url: URL) {
        self.url = url
        let item = AVPlayerItem(url: url)
        item.preferredForwardBufferDuration = 5
        _player = State(initialValue: AVPlayer(playerItem: item))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            FeedPlayerLayerView(player: player)
                .background(Color.black)

            // Keep playback control above the video layer and separate from the seek controls.
            Button {
                togglePlayback()
            } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 54, height: 54)
                    .background(.black.opacity(0.68), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPlaying ? "Pause video" : "Play video")
            .zIndex(2)

            VStack(spacing: 5) {
                HStack {
                    Spacer()
                    Button {
                        isMuted.toggle()
                        player.isMuted = isMuted
                    } label: {
                        Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 27, height: 27)
                            .background(.black.opacity(0.65), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isMuted ? "Unmute video" : "Mute video")
                }

                Spacer(minLength: 0)

                TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                    let duration = player.currentItem?.duration.seconds ?? 0
                    let current = player.currentTime().seconds
                    let safeDuration = duration.isFinite && duration > 0 ? duration : 0
                    let safeCurrent = current.isFinite && current >= 0 ? current : 0

                    VStack(spacing: 1) {
                        Slider(
                            value: Binding(
                                get: {
                                    isSeeking
                                        ? seekValue
                                        : min(safeCurrent, max(safeDuration, 0.1))
                                },
                                set: { seekValue = $0 }
                            ),
                            in: 0...max(safeDuration, 0.1),
                            onEditingChanged: { editing in
                                isSeeking = editing
                                if !editing {
                                    let target = CMTime(
                                        seconds: seekValue,
                                        preferredTimescale: 600
                                    )
                                    player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
                                }
                            }
                        )
                        .tint(Color(red: 0, green: 0.96, blue: 0.83))
                        .controlSize(.mini)
                        .frame(height: 13)

                        HStack {
                            Text(timeLabel(isSeeking ? seekValue : safeCurrent))
                            Spacer()
                            Text(timeLabel(safeDuration))
                        }
                        .font(.system(size: 8, weight: .medium, design: .monospaced))
                        .foregroundColor(.white.opacity(0.95))
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(.black.opacity(0.58))
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                }
            }
            .padding(7)
        }
        .onAppear {
            player.isMuted = isMuted
            FeedVideoPlaybackCoordinator.activate(player)
            player.play()
            isPlaying = true
        }
        .onDisappear {
            FeedVideoPlaybackCoordinator.deactivate(player)
        }
        .onChange(of: url) { _, newURL in
            let item = AVPlayerItem(url: newURL)
            item.preferredForwardBufferDuration = 5
            player.replaceCurrentItem(with: item)
            player.isMuted = isMuted
            FeedVideoPlaybackCoordinator.activate(player)
            player.play()
            isPlaying = true
        }
    }

    private func togglePlayback() {
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            FeedVideoPlaybackCoordinator.activate(player)
            player.play()
            isPlaying = true
        }
    }

    private func timeLabel(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return "\(total / 60):\(String(format: "%02d", total % 60))"
    }
}
