import SwiftUI
import FirebaseFirestore
import FirebaseAuth
struct DiscoverView: View {

    // MARK: App theme colors
    var background: Color { PT.bg }
    var cardColor: Color { PT.card }
    var violet: Color { PT.accent }
    var mint: Color { PT.highlight }

    // MARK: UI states
    @State private var searchText: String
    @State private var selectedTab: String
    @State private var wishlistVisibility = "private"
    @State private var wishlistVisibilityLoaded = false
    @State private var isSavingVisibility = false
    @State private var visibilityError = ""
    @State private var gameToEdit: Game?
    @State private var showPlayStatusOptions = false
    private let playStatuses = [
        "Not started",
        "Currently playing",
        "Completed",
        "On hold",
        "Dropped"
    ]
    init(favoritesOnly: Bool = false, gameName: String = "") {
        _searchText = State(initialValue: gameName)
        _selectedTab = State(initialValue: favoritesOnly ? "Favorites" : "All games")
    }
    @State private var showPlatforms = false

    // MARK: Firebase states
    @State private var games: [Game] = []
    @State private var userId: String?
    @State private var listener: ListenerRegistration?
    @State private var isLoading = true
    @State private var savingGameIds: Set<String> = []
    @State private var errorMessage = ""
    @State private var gameToRemove: Game?
    @State private var showRemoveConfirmation = false
    let tabs = ["All games", "Favorites", "Wishlist"]
    let platforms = [
        "Steam",
        "PlayStation",
        "Xbox",
        "Nintendo Switch"
    ]

    // MARK: Game model
    struct Game: Identifiable {
        let id: String
        let name: String
        let initials: String
        let status: String
        let hours: Int
        var favorite: Bool
        let lastPlayed: Date?
        var rawgId: Int? = nil
        var imageURL: String = ""
        var genre: String = ""
        var rating: Double = 0
        var released: String = ""
        var collection: String = "library"
        var playStatus: String = "Not started"
        static func libraryQuery(for userID: String) -> Query {
            Firestore.firestore()
                .collection("games")
                .whereField("userId", isEqualTo: userID)
        }
        static func fromLibrarySnapshot(
            _ snapshot: QuerySnapshot
        ) -> [Game] {
            snapshot.documents.compactMap { document in
                let data = document.data()
                guard !isLegacySample(documentID: document.documentID, data: data),
                      let name = data["name"] as? String,
                      let initials = data["initials"] as? String
                else {
                    return nil
                }
                return Game(
                    id: document.documentID,
                    name: name,
                    initials: initials,
                    status: data["status"] as? String ?? "",
                    hours: data["hours"] as? Int ?? 0,
                    favorite: data["favorite"] as? Bool ?? false,
                    lastPlayed: (data["lastPlayed"] as? Timestamp)?.dateValue(),
                    rawgId: data["rawgId"] as? Int,
                    imageURL: data["imageURL"] as? String ?? "",
                    genre: data["genre"] as? String ?? "",
                    rating: data["rating"] as? Double ?? 0,
                    released: data["released"] as? String ?? "",
                    collection: data["collection"] as? String ?? "library",
                    playStatus: data["playStatus"] as? String ?? "Not started"
                )
            }.sorted {
                $0.name.localizedCaseInsensitiveCompare($1.name)
                    == .orderedAscending
            }
        }
        // Earlier builds seeded these exact account-scoped rows into Firestore.
        private static func isLegacySample(documentID: String, data: [String: Any]) -> Bool {
            let samples: [String: (String, String, Int)] = [
                "VAL": ("Valorant", "Playing now", 42),
                "OW": ("Overwatch 2", "18h played", 18),
                "FN": ("Fortnite", "11h played", 11),
                "RL": ("Rocket League", "8h played", 8)
            ]
            guard let owner = data["userId"] as? String,
                  let initials = data["initials"] as? String,
                  let (name, status, hours) = samples[initials],
                  data["rawgId"] == nil else { return false }
            return documentID == "\(owner)_\(initials)"
                && data["name"] as? String == name
                && data["status"] as? String == status
                && data["hours"] as? Int == hours
        }

        // Game cover colors
        var colors: [Color] {
            switch initials {
            case "VAL":
                return [.pink, .red, .purple]
            case "OW":
                return [.yellow, .orange]
            case "FN":
                return [.purple, .blue, .cyan]
            case "RL":
                return [.blue, .indigo]
            default:
                return [.purple, .blue]
            }
        }
    }

    // MARK: Search and filtering
    var searchedGames: [Game] {
        games.filter { game in
            searchText.isEmpty ||
            game.name.localizedCaseInsensitiveContains(searchText)
        }
    }
    var filteredGames: [Game] {
        switch selectedTab {
        case "Favorites":
            return searchedGames.filter {
                $0.collection == "library" && $0.favorite
            }
        case "Wishlist":
            return searchedGames.filter {
                $0.collection == "wishlist"
            }
        default:
            return searchedGames.filter {
                $0.collection == "library"
            }
        }
    }
    var visibleGamesAreEmpty: Bool {
        filteredGames.isEmpty
    }

    // MARK: Main Game Library screen
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Page heading
                VStack(alignment: .leading, spacing: 5) {
                    Text(
                        isLoading
                        ? "LOADING GAMES..."
                        : "\(games.filter { $0.collection == "library" }.count) GAMES IN LIBRARY"
                    )
                    .font(.caption)
                    .tracking(2)
                    .foregroundColor(PT.textSecondary)
                    Text("Game Library")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                }
                // Connect another platform
                platformSection
                // Browse external game catalog
                NavigationLink {
                    GameCatalogView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "gamecontroller.fill")
                            .font(.title2)
                            .foregroundColor(mint)
                            .padding(12)
                            .background(mint.opacity(0.1))
                            .cornerRadius(12)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Browse Game Catalog")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                            Text("Discover new games from RAWG.")
                                .font(.caption2)
                                .foregroundColor(PT.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .foregroundColor(PT.textSecondary)
                    }
                    .padding()
                    .background(cardColor)
                    .cornerRadius(16)
                }
                .buttonStyle(.plain)
                // Search bar
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(PT.textSecondary)
                    TextField(
                        "Search your games",
                        text: $searchText
                    )
                    .textFieldStyle(.plain)
                    .foregroundColor(PT.text)
                    .tint(mint)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .frame(maxWidth: .infinity)
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(PT.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
                .background(cardColor)
                .cornerRadius(14)
                // Filter tabs
                HStack(spacing: 4) {
                    ForEach(tabs, id: \.self) { tab in
                        Button {
                            selectedTab = tab
                        } label: {
                            Text(tab)
                                .font(.caption)
                                .fontWeight(.semibold)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    selectedTab == tab
                                    ? violet : Color.clear
                                )
                                .cornerRadius(10)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .background(cardColor)
                .cornerRadius(14)
                if selectedTab == "Wishlist" {
                    wishlistPrivacySection
                        .task {
                            await loadWishlistVisibility()
                        }
                    Text("\(games.filter { $0.collection == "wishlist" }.count) GAMES IN WISHLIST")
                        .font(.caption)
                        .tracking(2)
                        .foregroundColor(PT.textSecondary)
                }
                // Firebase error message
                if !errorMessage.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundColor(.red)
                        Button("Retry") {
                            Task {
                                await loadGames()
                            }
                        }
                        .font(.caption)
                        .foregroundColor(mint)
                        .disabled(isLoading)
                    }
                }
                // Firebase loading indicator
                if isLoading {
                    VStack(spacing: 12) {
                        ProgressView()
                            .tint(mint)
                        Text("Loading games...")
                            .font(.caption)
                            .foregroundColor(PT.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(30)
                } else {
                    // Two-column game grid
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible()),
                            GridItem(.flexible())
                        ],
                        spacing: 20
                    ) {
                        ForEach(filteredGames) { game in
                            gameCard(game: game)
                        }
                    }
                    // Empty results message
                    if visibleGamesAreEmpty &&
                        errorMessage.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName:
                                selectedTab == "Favorites"
                                ? "heart" : "magnifyingglass"
                            )
                            .font(.system(size: 35))
                            .foregroundColor(PT.textSecondary)
                            Text(
                                selectedTab == "Favorites" &&
                                searchText.isEmpty
                                ? "No favorite games yet"
                                : "No games found"
                            )
                            .font(.headline)
                            Text(
                                selectedTab == "Favorites" &&
                                searchText.isEmpty
                                ? "Tap the heart on a game to add it to your favorites."
                                : "Try searching for another game."
                            )
                            .font(.caption)
                            .foregroundColor(PT.textSecondary)
                            .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(30)
                    }
                }
            }
            .padding(20)
        }
        .foregroundColor(PT.text)
        .background(background.ignoresSafeArea())
        // Load games when screen opens
        .task {
            await loadGames()
        }
        // Stop Firebase listener when leaving
        .onDisappear {
            listener?.remove()
            listener = nil
        }
        .confirmationDialog(
            gameToEdit?.collection == "wishlist" ? "Move to Library — Select Play Status" : "Edit Play Status",
            isPresented: $showPlayStatusOptions,
            titleVisibility: .visible
        ) {
            ForEach(playStatuses, id: \.self) { status in
                Button(status) {
                    if let game = gameToEdit {
                        Task {
                            if game.collection == "wishlist" {
                                await moveGame(game: game, collection: "library", status: status)
                            } else {
                                await updatePlayStatus(game: game, status: status)
                            }
                        }
                    }
                }
            }
            Button("Cancel", role: .cancel) {
                gameToEdit = nil
            }
        } message: {
            Text(gameToEdit?.name ?? "Select play status")
        }
        .alert("Remove game?", isPresented: $showRemoveConfirmation) {
            Button("Cancel", role: .cancel) {
                gameToRemove = nil
            }
            Button("Remove", role: .destructive) {
                if let game = gameToRemove {
                    Task {
                        await removeGame(game: game)
                    }
                }
            }
        } message: {
            Text("Remove \(gameToRemove?.name ?? "this game") from your \(gameToRemove?.collection == "wishlist" ? "wishlist" : "library")?")
        }
    }

    // MARK: Firebase - Load game library
    @MainActor
    private func loadGames() async {
        listener?.remove()
        listener = nil
        isLoading = true
        errorMessage = ""
        userId = nil
        games = []
        defer {
            isLoading = false
        }
        do {
            let uid = try await AuthService.shared
                .signInIfNeeded()
            guard !Task.isCancelled else {
                return
            }
            userId = uid
            startGamesListener(userId: uid)
            print("Game library connected to Firebase")
        } catch {
            errorMessage =
                "Unable to load games: \(error.localizedDescription)"
        }
    }

    // MARK: Firebase - Real-time game listener
    @MainActor
    private func startGamesListener(userId: String) {
        listener?.remove()
        listener = Game.libraryQuery(for: userId)
            .addSnapshotListener { snapshot, error in
                if let error = error {
                    let message = error.localizedDescription
                    Task { @MainActor in
                        errorMessage = message
                    }
                    return
                }
                guard let snapshot = snapshot else {
                    return
                }
                let loadedGames = Game.fromLibrarySnapshot(snapshot)
                Task { @MainActor in
                    guard self.userId == userId, Auth.auth().currentUser?.uid == userId else { return }
                    games = loadedGames
                }
            }
    }

    // MARK: Firebase - Update favorites
    @MainActor
    private func toggleFavorite(game: Game) async {
        guard let uid = userId,
              Auth.auth().currentUser?.uid == uid,
              !savingGameIds.contains(game.id)
        else {
            return
        }
        savingGameIds.insert(game.id)
        errorMessage = ""
        defer {
            savingGameIds.remove(game.id)
        }
        do {
            let newFavoriteValue = !game.favorite
            try await Firestore.firestore()
                .collection("games")
                .document(game.id)
                .updateData([
                    "favorite": newFavoriteValue,
                    "updatedAt": FieldValue.serverTimestamp()
                ])
            if let index = games.firstIndex(where: {
                $0.id == game.id
            }) {
                games[index].favorite = newFavoriteValue
            }
            print("Favorite updated: \(game.name)")
        } catch {
            errorMessage =
                "Unable to update favorite: \(error.localizedDescription)"
        }
    }
    @MainActor
    private func updatePlayStatus(
        game: Game,
        status: String
    ) async {
        errorMessage = ""
        do {
            try await GameLibraryService.shared
                .updatePlayStatus(
                    documentId: game.id,
                    playStatus: status
                )
            if let index = games.firstIndex(
                where: { $0.id == game.id }
            ) {
                games[index].playStatus = status
            }
            gameToEdit = nil
        } catch {
            errorMessage = "Unable to update play status: \(error.localizedDescription)"
        }
    }

    // MARK: Expandable platform section
    @MainActor
    private func moveGame(game: Game, collection: String, status: String = "Not started") async {
        guard let uid = userId, Auth.auth().currentUser?.uid == uid,
              !savingGameIds.contains(game.id) else { return }
        savingGameIds.insert(game.id)
        defer { savingGameIds.remove(game.id) }
        errorMessage = ""
        do {
            try await GameLibraryService.shared.moveGame(
                documentId: game.id, collection: collection, playStatus: status
            )
            guard userId == uid, Auth.auth().currentUser?.uid == uid else { return }
            if let index = games.firstIndex(where: { $0.id == game.id }) {
                games[index].collection = collection
                games[index].playStatus = collection == "wishlist" ? "" : status
                games[index].favorite = false
            }
            gameToEdit = nil
        } catch {
            errorMessage = "Unable to move game: \(error.localizedDescription)"
        }
    }
    @MainActor
    private func removeGame(game: Game) async {
        errorMessage = ""
        do {
            try await GameLibraryService.shared.removeGame(
                documentId: game.id
            )
            games.removeAll { $0.id == game.id }
            gameToRemove = nil
        } catch {
            errorMessage = "Unable to remove game: \(error.localizedDescription)"
        }
    }
    private var wishlistPrivacySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "lock.shield.fill")
                    .font(.title2)
                    .foregroundColor(mint)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Wishlist Visibility")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                    Text("Save a visibility preference for future wishlist sharing.")
                        .font(.caption)
                        .foregroundColor(PT.textSecondary)
                }
                Spacer()
            }
            Divider()
            privacyOption(
                title: "Private",
                subtitle: "Only you",
                icon: "lock.fill",
                value: "private"
            )
            privacyOption(
                title: "Friends only",
                subtitle: "Your accepted friends",
                icon: "person.2.fill",
                value: "friends"
            )
            privacyOption(
                title: "Followers",
                subtitle: "People who follow you",
                icon: "person.3.fill",
                value: "followers"
            )
            if !wishlistVisibilityLoaded && visibilityError.isEmpty {
                ProgressView()
                    .tint(mint)
            }
            if isSavingVisibility {
                Text("Saving preference...")
                    .font(.caption)
                    .foregroundColor(PT.textSecondary)
            }
            if !visibilityError.isEmpty {
                Text(visibilityError)
                    .font(.caption)
                    .foregroundColor(.red)
                Button("Retry") {
                    Task {
                        await loadWishlistVisibility()
                    }
                }
                .font(.caption)
                .foregroundColor(mint)
            }
        }
        .padding()
        .background(cardColor)
        .cornerRadius(16)
    }
    private func privacyOption(
        title: String,
        subtitle: String,
        icon: String,
        value: String
    ) -> some View {
        Button {
            Task {
                await saveWishlistVisibility(value)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundColor(mint)
                    .frame(width: 25)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.subheadline)
                        .fontWeight(.medium)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(PT.textSecondary)
                }
                Spacer()
                Image(
                    systemName: wishlistVisibilityLoaded &&
                    wishlistVisibility == value
                    ? "checkmark.circle.fill"
                    : "circle"
                )
                .foregroundColor(
                    wishlistVisibilityLoaded &&
                    wishlistVisibility == value
                    ? mint
                    : .gray
                )
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        .disabled(isSavingVisibility || !wishlistVisibilityLoaded)
    }
    @MainActor
    private func loadWishlistVisibility() async {
        wishlistVisibilityLoaded = false
        visibilityError = ""
        do {
            wishlistVisibility = try await GameLibraryService.shared
                .fetchWishlistVisibility()
            wishlistVisibilityLoaded = true
        } catch {
            visibilityError = error.localizedDescription
        }
    }
    @MainActor
    private func saveWishlistVisibility(_ value: String) async {
        guard !isSavingVisibility,
              wishlistVisibilityLoaded else { return }
        isSavingVisibility = true
        visibilityError = ""
        defer {
            isSavingVisibility = false
        }
        do {
            try await GameLibraryService.shared
                .updateWishlistVisibility(value)
            wishlistVisibility = value
        } catch {
            visibilityError = error.localizedDescription
        }
    }
    var platformSection: some View {
        VStack(spacing: 12) {
            Button {
                withAnimation(.easeInOut) {
                    showPlatforms.toggle()
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "plus")
                        .font(.title2)
                        .foregroundColor(mint)
                        .padding(12)
                        .background(mint.opacity(0.1))
                        .cornerRadius(12)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Connect another platform")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                        Text("Platform integration is coming soon.")
                            .font(.caption2)
                            .foregroundColor(PT.textSecondary)
                    }
                    Spacer()
                    Image(
                        systemName: showPlatforms
                        ? "chevron.up" : "chevron.down"
                    )
                    .foregroundColor(PT.textSecondary)
                }
            }
            .buttonStyle(.plain)
            if showPlatforms {
                ForEach(platforms, id: \.self) { platform in
                    Divider()
                    HStack(spacing: 12) {
                        Image(systemName: "gamecontroller")
                            .font(.title3)
                            .foregroundColor(mint)
                            .frame(width: 30)
                        Text(platform)
                            .font(.subheadline)
                            .fontWeight(.medium)
                        Spacer()
                        // Future platform integration
                        Text("Coming soon")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(violet)
                            .cornerRadius(8)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding()
        .background(cardColor)
        .cornerRadius(16)
    }

    // MARK: Reusable game card
    func gameCard(game: Game) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                if let rawgId = game.rawgId {
                    NavigationLink {
                        GameDetailsView(
                            game: RAWGGame(
                                id: rawgId,
                                name: game.name,
                                background_image: game.imageURL,
                                released: game.released,
                                rating: game.rating,
                                genres: nil,
                                platforms: nil
                            )
                        )
                    } label: {
                        gameCover(game: game)
                    }
                    .buttonStyle(.plain)
                } else {
                    gameCover(game: game)
                }
                if game.collection == "library" {
                    Button {
                        Task {
                            await toggleFavorite(game: game)
                        }
                    } label: {
                        Image(systemName: game.favorite ? "heart.fill" : "heart")
                            .font(.system(size: 16))
                            .foregroundColor(game.favorite ? .pink : .white)
                            .frame(width: 44, height: 44)
                            .background(Color.black.opacity(0.85))
                            .clipShape(Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(savingGameIds.contains(game.id))
                    .padding(8)
                }
            }
            .overlay(alignment: .topLeading) {
                Menu {
                    if game.collection == "library" {
                        Button {
                            gameToEdit = game
                            showPlayStatusOptions = true
                        } label: {
                            Label("Edit Play Status", systemImage: "pencil")
                        }
                        Button {
                            Task { await moveGame(game: game, collection: "wishlist") }
                        } label: {
                            Label("Move to Wishlist", systemImage: "bookmark")
                        }
                    } else {
                        Button {
                            gameToEdit = game
                            showPlayStatusOptions = true
                        } label: {
                            Label("Move to Library", systemImage: "books.vertical")
                        }
                    }
                    Button(role: .destructive) {
                        gameToRemove = game
                        showRemoveConfirmation = true
                    } label: {
                        Label(game.collection == "wishlist" ? "Remove from Wishlist" : "Remove from Library", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .padding(10)
                        .background(Color.black.opacity(0.85))
                        .clipShape(Circle())
                }
                .disabled(savingGameIds.contains(game.id))
                .padding(8)
            }
            Text(game.name)
                .font(.subheadline)
                .fontWeight(.semibold)
                .lineLimit(2)
            if !game.genre.isEmpty {
                Text(game.genre)
                    .font(.caption)
                    .foregroundColor(PT.textSecondary)
            }
            if !game.released.isEmpty {
                Text(String(game.released.prefix(4)))
                    .font(.caption)
                    .foregroundColor(PT.textSecondary)
            }
            if game.collection == "wishlist" {
                Text("In your wishlist")
                    .font(.caption)
                    .foregroundColor(.purple)
            } else {
                Text(game.playStatus)
                    .font(.caption)
                    .fontWeight(
                        game.playStatus == "Currently playing"
                        ? .semibold : .regular
                    )
                    .foregroundColor(
                        game.playStatus == "Currently playing"
                        ? .green : .gray
                    )
            }
        }
    }
    func gameCover(game: Game) -> some View {
        Color.clear
            .frame(height: 145)
            .overlay {
                AsyncImage(url: URL(string: game.imageURL)) { phase in
                    if let image = phase.image {
                        image
                            .resizable()
                            .scaledToFill()
                    } else {
                        LinearGradient(
                            colors: game.colors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .overlay {
                            VStack(spacing: 12) {
                                Image(systemName: "gamecontroller")
                                    .font(.system(size: 30))
                                Text(game.initials)
                                    .font(.headline)
                                    .tracking(2)
                            }
                        }
                    }
                }
            }
            .clipped()
            .cornerRadius(18)
            .contentShape(Rectangle())
    }
}
