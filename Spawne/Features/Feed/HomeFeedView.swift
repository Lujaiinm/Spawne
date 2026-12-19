import SwiftUI
import AVKit

// MARK: - Feed Comment Model

struct FeedComment: Identifiable {
    let id: String
    let authorName: String
    let text: String

    init(
        id: String = UUID().uuidString,
        authorName: String,
        text: String
    ) {
        self.id = id
        self.authorName = authorName
        self.text = text
    }
}

struct HomeFeedView: View {

    @State private var showCreatePost = false
    @State private var selectedFilter = "For You"
    @State private var searchText = ""
    @State private var likedPosts: Set<UUID> = []
    @State private var savedPosts: Set<UUID> = []
    @State private var selectedPostID: SelectedPost?
    @State private var posts = FeedPost.samples
    @State private var isLoading = false
    @State private var feedError: String?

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

    private let purple = Color(red: 0.42, green: 0.17, blue: 0.85)
    private let mint = Color(red: 0.0, green: 0.96, blue: 0.83)
    private let background = Color(red: 0.055, green: 0.055, blue: 0.08)
    private let cardColor = Color(red: 0.09, green: 0.09, blue: 0.13)

    // MARK: - Filtering

    private var filteredPosts: [FeedPost] {
        posts.filter { post in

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

            return matchesSearch && matchesFollowing && matchesGame
        }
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
            .task {
                await loadPosts()
            }
            .refreshable {
                await loadPosts()
            }
            .sheet(isPresented: $showCreatePost) {
                CreatePostView { content, game, mediaURL, mediaType in
                    await publishPost(
                        content: content,
                        game: game,
                        mediaURL: mediaURL,
                        mediaType: mediaType
                    )
                }
                .preferredColorScheme(.dark)
            }
            .sheet(item: $selectedPostID) { selected in
                if let index = posts.firstIndex(where: {
                    $0.id == selected.id
                }) {
                    CommentsSheet(post: posts[index]) { newComment in
                        await addComment(newComment, to: posts[index])
                    }
                    .preferredColorScheme(.dark)
                }
            }
            .sheet(item: $editingPost) { post in
                EditPostSheet(post: post) { newContent in
                    await updatePost(newContent, for: post)
                }
                .preferredColorScheme(.dark)
            }
            .sheet(isPresented: $showGameFilters) {
                GameFilterSheet(
                    games: availableGames,
                    selectedGames: $selectedGames
                )
                .preferredColorScheme(.dark)
            }
            .alert(
                "Delete Post?",
                isPresented: $showDeleteConfirmation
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

            // Load the accounts followed by the current user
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

            let bookmarkedIDs = try await DatabaseService.shared
                .fetchBookmarkedPostIDs(postIDs: postIDs)

            likedPosts = Set(
                fetchedPosts.compactMap { post in
                    guard let id = post.firestoreID,
                          likedIDs.contains(id) else {
                        return nil
                    }
                    return post.id
                }
            )

            savedPosts = Set(
                fetchedPosts.compactMap { post in
                    guard let id = post.firestoreID,
                          bookmarkedIDs.contains(id) else {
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

            likedPosts.remove(post.id)
            savedPosts.remove(post.id)

            postToDelete = nil
            await loadPosts()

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

        guard let firestoreID = post.firestoreID else {
            feedError = "This sample post cannot receive saved comments."
            return nil
        }

        do {
            let displayName = try await getCurrentDisplayName()

            let newComment = try await DatabaseService.shared.addComment(
                postId: firestoreID,
                authorName: displayName,
                text: comment
            )

            await loadPosts()
            return newComment

        } catch {
            feedError = "Couldn't add your comment."
            print("Error adding comment: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Like

    @MainActor
    private func toggleLike(for post: FeedPost) {
        guard let firestoreID = post.firestoreID else { return }

        let wasLiked = likedPosts.contains(post.id)

        if wasLiked {
            likedPosts.remove(post.id)
        } else {
            likedPosts.insert(post.id)
        }

        Task {
            do {
                try await DatabaseService.shared.toggleLike(
                    postId: firestoreID,
                    isLiked: wasLiked
                )

                await loadPosts()

            } catch {
                if wasLiked {
                    likedPosts.insert(post.id)
                } else {
                    likedPosts.remove(post.id)
                }

                feedError = "Couldn't update like."
                print(error.localizedDescription)
            }
        }
    }

    // MARK: - Bookmark

    @MainActor
    private func toggleBookmark(for post: FeedPost) {
        guard let firestoreID = post.firestoreID else { return }

        let wasSaved = savedPosts.contains(post.id)

        if wasSaved {
            savedPosts.remove(post.id)
        } else {
            savedPosts.insert(post.id)
        }

        Task {
            do {
                try await DatabaseService.shared.toggleBookmark(
                    postId: firestoreID,
                    isBookmarked: wasSaved
                )
            } catch {
                if wasSaved {
                    savedPosts.insert(post.id)
                } else {
                    savedPosts.remove(post.id)
                }

                feedError = "Couldn't save this post."
                print(error.localizedDescription)
            }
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
                    .foregroundColor(.white)
            }

            Spacer()

            NavigationLink {
                NotificationsView()
            } label: {
                ZStack(alignment: .topTrailing) {
                    Circle()
                        .fill(cardColor)
                        .frame(width: 44, height: 44)
                        .overlay {
                            Image(systemName: "bell")
                                .font(.system(size: 18))
                                .foregroundColor(.white)
                        }

                    Circle()
                        .fill(mint)
                        .frame(width: 8, height: 8)
                        .offset(x: -9, y: 9)
                }
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Search

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.gray)

            TextField("Search players, games, posts...", text: $searchText)
                .font(.system(size: 13))
                .foregroundColor(.white)
                .tint(mint)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.gray)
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

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    storyItem(name: "Your story", symbol: "plus", isAdd: true, color: purple)
                    storyItem(name: "Lujain", symbol: "person.fill", isAdd: false, color: .purple)
                    storyItem(name: "Noor", symbol: "gamecontroller.fill", isAdd: false, color: .blue)
                    storyItem(name: "Ahmed", symbol: "bolt.fill", isAdd: false, color: .orange)
                    storyItem(name: "Sara", symbol: "star.fill", isAdd: false, color: .pink)
                    storyItem(name: "Ali", symbol: "crown.fill", isAdd: false, color: mint)
                }
            }
        }
    }

    private func storyItem(
        name: String,
        symbol: String,
        isAdd: Bool,
        color: Color
    ) -> some View {
        VStack(spacing: 7) {
            ZStack(alignment: .bottomTrailing) {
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

                Circle()
                    .fill(color.opacity(0.22))
                    .frame(width: 51, height: 51)
                    .overlay {
                        Image(systemName: symbol)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .frame(width: 59, height: 59)

                if isAdd {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 19, height: 19)
                        .background(purple)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(background, lineWidth: 2))
                }
            }

            Text(name)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.white.opacity(0.8))
        }
        .frame(width: 65)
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
                        .foregroundColor(.white)

                    Text("What's happening in your world?")
                        .font(.system(size: 11))
                        .foregroundColor(.gray)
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
                    .stroke(Color.white.opacity(0.07), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Tournament

    private var tournamentCard: some View {
        NavigationLink {
            TournamentView()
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

                Circle()
                    .fill(mint.opacity(0.10))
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
                                .fill(mint)
                                .frame(width: 6, height: 6)

                            Text("WEEKLY TOURNAMENT")
                                .font(.system(size: 9, weight: .bold))
                                .tracking(1.3)
                                .foregroundColor(mint)
                        }

                        Text("Gulf Clash")
                            .font(.system(size: 23, weight: .bold))
                            .foregroundColor(.white)

                        Text("Compete. Conquer. Claim your victory.")
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.75))

                        HStack(spacing: 7) {
                            Text("Explore tournament")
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
                        .foregroundColor(.white)

                    Text("Discover what's happening")
                        .font(.system(size: 11))
                        .foregroundColor(.gray)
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

            HStack(spacing: 9) {
                filterButton("For You")
                filterButton("Following")
            }

            if !selectedGames.isEmpty {
                HStack(spacing: 6) {
                    Text("Games:")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.gray)

                    Text(selectedGames.sorted().joined(separator: ", "))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(mint)

                    Button {
                        selectedGames.removeAll()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(.gray)
                    }
                    .buttonStyle(.plain)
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
                .foregroundColor(selectedFilter == title ? .white : .gray)
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background {
                    Capsule()
                        .fill(selectedFilter == title ? purple : cardColor)
                }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Post Card

    private func postCard(_ post: FeedPost) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Circle()
                    .fill(post.avatarColor.opacity(0.25))
                    .frame(width: 43, height: 43)
                    .overlay {
                        Text(post.initials)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                    }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(post.author)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)

                        if post.verified {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 11))
                                .foregroundColor(mint)
                        }
                    }

                    Text("\(post.game) · \(post.time)")
                        .font(.system(size: 10))
                        .foregroundColor(.gray)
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
                            .foregroundColor(.gray)
                            .frame(width: 32, height: 36)
                            .contentShape(Rectangle())
                    }
                }

                Button {
                    toggleBookmark(for: post)
                } label: {
                    Image(
                        systemName: savedPosts.contains(post.id)
                        ? "bookmark.fill"
                        : "bookmark"
                    )
                    .font(.system(size: 17))
                    .foregroundColor(
                        savedPosts.contains(post.id) ? mint : .gray
                    )
                }
                .buttonStyle(.plain)
            }

            Text(post.content)
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.9))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

            postMedia(post)

            HStack(spacing: 5) {
                Image(systemName: "heart.fill")
                    .foregroundColor(.pink)

                Text("\(post.likes) likes")
                    .foregroundColor(.gray)

                Text("·")
                    .foregroundColor(.gray)

                Text("\(post.comments.count) comments")
                    .foregroundColor(.gray)

                Spacer()
            }
            .font(.system(size: 10, weight: .medium))

            Divider()
                .overlay(Color.white.opacity(0.08))

            HStack {
                Button {
                    toggleLike(for: post)
                } label: {
                    actionLabel(
                        icon: likedPosts.contains(post.id) ? "heart.fill" : "heart",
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

                ShareLink(item: "\(post.content) — Shared on Spawne") {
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
                .stroke(Color.white.opacity(0.06), lineWidth: 1)
        }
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
                VideoPlayer(player: AVPlayer(url: url))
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
                .foregroundColor(.gray)

            Text("No posts found")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)

            Text("Try changing your search or filters.")
                .font(.system(size: 11))
                .foregroundColor(.gray)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private var footer: some View {
        Text("You're all caught up ✨")
            .font(.system(size: 10, weight: .medium))
            .foregroundColor(.gray)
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
                .foregroundColor(.white)

            Text(subtitle)
                .font(.system(size: 10))
                .foregroundColor(.gray)
        }
    }
}

// MARK: - Game Filter Sheet

struct GameFilterSheet: View {

    let games: [String]
    @Binding var selectedGames: Set<String>

    @Environment(\.dismiss) private var dismiss

    private let mint = Color(red: 0.0, green: 0.96, blue: 0.83)
    private let background = Color(red: 0.055, green: 0.055, blue: 0.08)
    private let cardColor = Color(red: 0.09, green: 0.09, blue: 0.13)

    var body: some View {
        NavigationStack {
            ZStack {
                background.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 15) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Filter by game")
                            .font(.system(size: 21, weight: .bold))
                            .foregroundColor(.white)

                        Text("Choose one or more games to customize your feed.")
                            .font(.system(size: 12))
                            .foregroundColor(.gray)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 15)

                    if games.isEmpty {
                        Text("No games available yet.")
                            .font(.system(size: 13))
                            .foregroundColor(.gray)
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
                                            .foregroundColor(.white)

                                        Spacer()

                                        Image(
                                            systemName: selectedGames.contains(game)
                                            ? "checkmark.circle.fill"
                                            : "circle"
                                        )
                                        .foregroundColor(
                                            selectedGames.contains(game) ? mint : .gray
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
                        }
                        .foregroundColor(.gray)
                        .frame(maxWidth: .infinity)
                        .padding(13)
                        .background(cardColor)
                        .clipShape(Capsule())

                        Button("Done") {
                            dismiss()
                        }
                        .fontWeight(.bold)
                        .foregroundColor(.black)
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

    private let mint = Color(red: 0.0, green: 0.96, blue: 0.83)
    private let background = Color(red: 0.055, green: 0.055, blue: 0.08)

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
                        .foregroundColor(.white)

                    TextEditor(text: $editedContent)
                        .scrollContentBackground(.hidden)
                        .font(.system(size: 14))
                        .foregroundColor(.white)
                        .tint(mint)
                        .padding(10)
                        .frame(minHeight: 180)
                        .background(Color.white.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 14))

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 12))
                            .foregroundColor(.red)
                    }

                    Text("Your attached photo or video will stay on the post.")
                        .font(.system(size: 11))
                        .foregroundColor(.gray)

                    Spacer()
                }
                .padding(20)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundColor(.gray)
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

    init(
        id: UUID = UUID(),
        firestoreID: String? = nil,
        authorId: String? = nil,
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
        mediaType: String? = nil
    ) {
        self.id = id
        self.firestoreID = firestoreID
        self.authorId = authorId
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
    let onAdd: (String) async -> FeedComment?

    @Environment(\.dismiss) private var dismiss

    @State private var commentText = ""
    @State private var comments: [FeedComment]
    @State private var isSending = false
    @State private var errorMessage: String?

    private let background = Color(red: 0.055, green: 0.055, blue: 0.08)
    private let mint = Color(red: 0.0, green: 0.96, blue: 0.83)

    init(
        post: FeedPost,
        onAdd: @escaping (String) async -> FeedComment?
    ) {
        self.post = post
        self.onAdd = onAdd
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
                                .foregroundColor(.white)
                                .padding(.vertical, 8)

                            Divider()
                                .overlay(Color.white.opacity(0.1))

                            if comments.isEmpty {
                                Text("No comments yet. Be the first to comment!")
                                    .font(.system(size: 12))
                                    .foregroundColor(.gray)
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
                                                .foregroundColor(.white)
                                            }

                                        VStack(alignment: .leading, spacing: 5) {
                                            Text(comment.authorName)
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundColor(mint)

                                            Text(comment.text)
                                                .font(.system(size: 12))
                                                .foregroundColor(.white)
                                        }

                                        Spacer()
                                    }
                                    .padding(12)
                                    .background(Color.white.opacity(0.04))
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
                            .foregroundColor(.white)
                            .padding(13)
                            .background(Color.white.opacity(0.07))
                            .clipShape(Capsule())

                        Button {
                            Task {
                                await sendComment()
                            }
                        } label: {
                            Group {
                                if isSending {
                                    ProgressView()
                                        .tint(.black)
                                } else {
                                    Image(systemName: "paperplane.fill")
                                        .font(.system(size: 17))
                                }
                            }
                            .foregroundColor(.black)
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
            .toolbarColorScheme(.dark, for: .navigationBar)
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
}

// MARK: - Preview

#Preview {
    HomeFeedView()
        .preferredColorScheme(.dark)
}
