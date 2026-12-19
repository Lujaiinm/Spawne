import SwiftUI

struct HomeFeedView: View {

    @ObservedObject private var dropStore = DropStore.shared

    @State private var showCreatePost = false
    @State private var selectedFilter = "For You"
    @State private var searchText = ""
    @State private var likedPosts: Set<UUID> = []
    @State private var savedPosts: Set<UUID> = []
    @State private var selectedPostID: SelectedPost?
    @State private var posts = FeedPost.samples
    @State private var isLoading = false
    @State private var feedError: String?

    private var purple: Color { dropStore.theme.glowColor }
    private var mint: Color { dropStore.theme.accentColor }
    private var background: Color { dropStore.theme.backgroundColor }
    private var cardColor: Color { dropStore.theme.cardColor }

    private var filteredPosts: [FeedPost] {
        let searched = posts.filter {
            searchText.isEmpty ||
            $0.author.localizedCaseInsensitiveContains(searchText) ||
            $0.game.localizedCaseInsensitiveContains(searchText) ||
            $0.content.localizedCaseInsensitiveContains(searchText)
        }

        if selectedFilter == "Following" {
            return searched.filter { $0.isFollowing }
        }

        return searched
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
                CreatePostView { content, game in
                    await publishPost(content: content, game: game)
                }
                .preferredColorScheme(.dark)
            }
            .sheet(item: $selectedPostID) { selected in
                if let index = posts.firstIndex(where: { $0.id == selected.id }) {
                    CommentsSheet(post: posts[index]) { newComment in
                        await addComment(newComment, to: posts[index])
                    }
                    .preferredColorScheme(.dark)
                }
            }
        }
    }

    // MARK: - Firebase

    @MainActor
    private func loadPosts() async {
        isLoading = true
        feedError = nil

        do {
            let fetchedPosts = try await DatabaseService.shared.fetchPosts()
            posts = fetchedPosts

            let postIDs = fetchedPosts.compactMap { $0.firestoreID }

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
            print("Error loading posts: \(error.localizedDescription)")
        }

        isLoading = false
    }

    @MainActor
    private func publishPost(content: String, game: String) async -> Bool {
        do {
            try await DatabaseService.shared.createPost(
                authorName: "Nova",
                content: content,
                game: game
            )

            await loadPosts()
            return true

        } catch {
            feedError = "Couldn't publish your post."
            print("Error creating post: \(error.localizedDescription)")
            return false
        }
    }

    @MainActor
    private func addComment(_ comment: String, to post: FeedPost) async -> Bool {
        guard let firestoreID = post.firestoreID else {
            feedError = "This sample post cannot receive saved comments."
            return false
        }

        do {
            try await DatabaseService.shared.addComment(
                postId: firestoreID,
                authorName: "Nova",
                text: comment
            )

            await loadPosts()
            return true

        } catch {
            feedError = "Couldn't add your comment."
            print("Error adding comment: \(error.localizedDescription)")
            return false
        }
    }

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

    // MARK: Header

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

            Button {
                // Notifications will be connected later.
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

    // MARK: Search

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

    // MARK: Stories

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

    // MARK: Create Post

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

    // MARK: Tournament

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

    // MARK: Feed Header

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

                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 18))
                    .foregroundColor(mint)
            }

            HStack(spacing: 9) {
                filterButton("For You")
                filterButton("Following")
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

    // MARK: Post Card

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

    // MARK: Empty Search

    private var emptySearch: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 30))
                .foregroundColor(.gray)

            Text("No posts found")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)

            Text("Try searching for something else.")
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

// MARK: Selected Post

struct SelectedPost: Identifiable {
    let id: UUID
}

// MARK: Feed Post Model

struct FeedPost: Identifiable {
    let id: UUID
    var firestoreID: String?

    let author: String
    let initials: String
    let game: String
    let time: String
    let content: String
    let likes: Int
    var comments: [String]
    let imageSymbol: String
    let avatarColor: Color
    let gradientColors: [Color]
    let verified: Bool
    let isFollowing: Bool

    init(
        id: UUID = UUID(),
        firestoreID: String? = nil,
        author: String,
        initials: String,
        game: String,
        time: String,
        content: String,
        likes: Int,
        comments: [String],
        imageSymbol: String,
        avatarColor: Color,
        gradientColors: [Color],
        verified: Bool,
        isFollowing: Bool
    ) {
        self.id = id
        self.firestoreID = firestoreID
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
    }

    static let samples: [FeedPost] = [
        FeedPost(
            author: "Lujain",
            initials: "LJ",
            game: "Valorant",
            time: "12 min ago",
            content: "That last round was INSANE! We really pulled it off 🔥",
            likes: 128,
            comments: ["That clutch was crazy!", "GG team!"],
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
            comments: ["Congrats!!"],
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
            comments: ["I'm in!", "Let's go 🔥"],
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

// MARK: Comments Sheet

struct CommentsSheet: View {
    let post: FeedPost
    let onAdd: (String) async -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var commentText = ""
    @State private var comments: [String]
    @State private var isSending = false
    @State private var errorMessage: String?

    @ObservedObject private var dropStore = DropStore.shared
    private var background: Color { dropStore.theme.backgroundColor }
    private var mint: Color { dropStore.theme.accentColor }

    init(
        post: FeedPost,
        onAdd: @escaping (String) async -> Bool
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
                                ForEach(Array(comments.enumerated()), id: \.offset) { index, comment in
                                    HStack(alignment: .top, spacing: 10) {
                                        Circle()
                                            .fill(Color.purple.opacity(0.3))
                                            .frame(width: 34, height: 34)
                                            .overlay {
                                                Image(systemName: "person.fill")
                                                    .font(.system(size: 13))
                                                    .foregroundColor(.white)
                                            }

                                        VStack(alignment: .leading, spacing: 5) {
                                            Text("Player \(index + 1)")
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundColor(mint)

                                            Text(comment)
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
                            commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || isSending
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

        let success = await onAdd(trimmed)

        if success {
            comments.append(trimmed)
            commentText = ""
        } else {
            errorMessage = "Couldn't add your comment. Please try again."
        }

        isSending = false
    }
}

#Preview {
    HomeFeedView()
        .preferredColorScheme(.dark)
}
