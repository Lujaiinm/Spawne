import SwiftUI
import FirebaseFirestore
import FirebaseAuth

struct DiscoverView: View {

    @ObservedObject private var dropStore = DropStore.shared

    // MARK: App theme colors (follow the equipped reward)

    private var background: Color { dropStore.theme.backgroundColor }
    private var cardColor: Color { dropStore.theme.cardColor }
    private var violet: Color { dropStore.theme.glowColor }
    private var mint: Color { dropStore.theme.accentColor }

    // MARK: UI states

    @State private var searchText: String
    @State private var selectedTab: String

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

    let tabs = ["All games", "Favorites", "Recently played"]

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

        static func libraryQuery(for userID: String) -> Query {
            Firestore.firestore().collection("games").whereField("userId", isEqualTo: userID)
        }

        static func fromLibrarySnapshot(_ snapshot: QuerySnapshot) -> [Game] {
            snapshot.documents.compactMap { document in
                let data = document.data()
                guard let name = data["name"] as? String,
                      let initials = data["initials"] as? String else { return nil }

                return Game(
                    id: document.documentID,
                    name: name,
                    initials: initials,
                    status: data["status"] as? String ?? "",
                    hours: data["hours"] as? Int ?? 0,
                    favorite: data["favorite"] as? Bool ?? false,
                    lastPlayed: (data["lastPlayed"] as? Timestamp)?.dateValue()
                )
            }
            .sorted { ($0.lastPlayed ?? .distantPast) > ($1.lastPlayed ?? .distantPast) }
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
        if selectedTab == "Favorites" {
            return searchedGames.filter { $0.favorite }
        }

        return searchedGames
    }

    var recentlyPlayedGames: [Game] {
        searchedGames
            .filter { $0.lastPlayed != nil }
            .sorted {
                ($0.lastPlayed ?? .distantPast) >
                ($1.lastPlayed ?? .distantPast)
            }
    }

    var visibleGamesAreEmpty: Bool {
        if selectedTab == "Recently played" {
            return recentlyPlayedGames.isEmpty
        }

        return filteredGames.isEmpty
    }

    // MARK: Main Game Library screen

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {

                // Page heading

                VStack(alignment: .leading, spacing: 5) {

                    Text("\(games.count) CONNECTED GAMES")
                        .font(.caption)
                        .tracking(2)
                        .foregroundColor(.gray)

                    Text("Game Library")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                }

                // Connect another platform

                platformSection

                // Search bar

                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.gray)

                    TextField(
                        "Search your games",
                        text: $searchText
                    )
                    .textFieldStyle(.plain)
                    .foregroundColor(.white)
                    .tint(mint)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .frame(maxWidth: .infinity)

                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.gray)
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
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(30)

                } else {

                    // Two-column game grid

                    if selectedTab != "Recently played" {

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
                    }

                    // Recently played section

                    if selectedTab != "Favorites" &&
                        !recentlyPlayedGames.isEmpty {

                        VStack(alignment: .leading, spacing: 16) {

                            Text("Recently played")
                                .font(.title2)
                                .fontWeight(.bold)

                            ForEach(recentlyPlayedGames) { game in
                                recentlyPlayedRow(game: game)
                            }
                        }
                        .padding(.top, 8)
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
                            .foregroundColor(.gray)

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
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(30)
                    }
                }
            }
            .padding(20)
        }
        .foregroundColor(.white)
        .background(background.ignoresSafeArea())
        .preferredColorScheme(.dark)

        // Load games when screen opens

        .task {
            await loadGames()
        }

        // Stop Firebase listener when leaving

        .onDisappear {
            listener?.remove()
            listener = nil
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

            let snapshot = try await Game.libraryQuery(for: uid).getDocuments(source: .server)

            // Create sample games for an empty library

            if snapshot.documents.isEmpty {
                try await createInitialGames(userId: uid)
            }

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

    // MARK: Firebase - Create initial game documents

    @MainActor
    private func createInitialGames(
        userId: String
    ) async throws {

        let database = Firestore.firestore()

        let initialGames: [[String: Any]] = [

            [
                "name": "Valorant",
                "initials": "VAL",
                "status": "Playing now",
                "hours": 42,
                "favorite": true,
                "lastPlayed": Timestamp(date: Date())
            ],

            [
                "name": "Overwatch 2",
                "initials": "OW",
                "status": "18h played",
                "hours": 18,
                "favorite": true,
                "lastPlayed": Timestamp(
                    date: Date().addingTimeInterval(-86400)
                )
            ],

            [
                "name": "Fortnite",
                "initials": "FN",
                "status": "11h played",
                "hours": 11,
                "favorite": false,
                "lastPlayed": Timestamp(
                    date: Date().addingTimeInterval(-172800)
                )
            ],

            [
                "name": "Rocket League",
                "initials": "RL",
                "status": "8h played",
                "hours": 8,
                "favorite": true,
                "lastPlayed": Timestamp(
                    date: Date().addingTimeInterval(-259200)
                )
            ]
        ]

        let batch = database.batch()

        for game in initialGames {

            guard let initials = game["initials"] as? String else {
                continue
            }

            let documentId = "\(userId)_\(initials)"

            var gameData = game

            gameData["userId"] = userId
            gameData["createdAt"] = FieldValue.serverTimestamp()

            let reference = database
                .collection("games")
                .document(documentId)

            batch.setData(gameData, forDocument: reference)
        }

        try await batch.commit()

        print("Initial game documents created")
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

    // MARK: Expandable platform section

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

                        Text("Import games from Steam, PlayStation or Xbox.")
                            .font(.caption2)
                            .foregroundColor(.gray)
                    }

                    Spacer()

                    Image(
                        systemName: showPlatforms
                        ? "chevron.up" : "chevron.down"
                    )
                    .foregroundColor(.gray)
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

                        Text("Connect")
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

        VStack(alignment: .leading, spacing: 6) {

            ZStack(alignment: .topTrailing) {

                // Game cover

                RoundedRectangle(cornerRadius: 18)
                    .fill(
                        LinearGradient(
                            colors: game.colors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 145)
                    .overlay {

                        VStack(spacing: 12) {

                            Image(systemName: "gamecontroller")
                                .font(.system(size: 30))

                            Text(game.initials)
                                .font(.headline)
                                .tracking(2)
                        }
                    }

                // Firebase favorite button

                Button {

                    Task {
                        await toggleFavorite(game: game)
                    }

                } label: {

                    Image(
                        systemName: game.favorite
                        ? "heart.fill" : "heart"
                    )
                    .font(.system(size: 16))
                    .foregroundColor(
                        game.favorite ? .pink : .white
                    )
                    .padding(10)
                    .background(Color.black.opacity(0.4))
                    .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(savingGameIds.contains(game.id))
                .accessibilityLabel(
                    game.favorite
                    ? "Remove from favorites"
                    : "Add to favorites"
                )
                .padding(8)
            }

            // Game name

            Text(game.name)
                .font(.subheadline)
                .fontWeight(.semibold)

            // Game activity

            HStack(spacing: 5) {

                if game.status == "Playing now" {

                    Circle()
                        .fill(mint)
                        .frame(width: 7, height: 7)
                }

                Text(game.status)
                    .font(.caption)
                    .foregroundColor(
                        game.status == "Playing now"
                        ? mint : .gray
                    )
            }
        }
    }

    // MARK: Recently played row

    func recentlyPlayedRow(game: Game) -> some View {

        HStack(spacing: 12) {

            RoundedRectangle(cornerRadius: 12)
                .fill(
                    LinearGradient(
                        colors: game.colors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 52, height: 58)
                .overlay {

                    Text(game.initials)
                        .font(.caption)
                        .fontWeight(.bold)
                }

            VStack(alignment: .leading, spacing: 5) {

                Text(game.name)
                    .font(.subheadline)
                    .fontWeight(.semibold)

                Text("\(game.hours)h this month")
                    .font(.caption)
                    .foregroundColor(.gray)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundColor(.gray)
        }
        .padding(12)
        .background(cardColor)
        .cornerRadius(14)
    }
}
