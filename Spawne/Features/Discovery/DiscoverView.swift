
import SwiftUI

struct DiscoverView: View {

    // MARK: App theme colors

    let background = Color(red: 14/255, green: 14/255, blue: 20/255)
    let cardColor = Color(red: 26/255, green: 28/255, blue: 40/255)
    let violet = Color(red: 108/255, green: 43/255, blue: 217/255)
    let mint = Color(red: 0, green: 245/255, blue: 212/255)

    // MARK: UI states

    @State private var searchText = ""
    @State private var selectedTab = "All games"
    @State private var showPlatforms = false

    let tabs = ["All games", "Favorites", "Recently played"]

    let platforms = [
        "Steam",
        "PlayStation",
        "Xbox",
        "Nintendo Switch"
    ]

    // MARK: Game model

    struct Game: Identifiable {
        var id: String { name }

        let name: String
        let initials: String
        let status: String
        let hours: Int
        let colors: [Color]
        var favorite: Bool
    }

    // Sample game data

    @State private var games = [
        Game(
            name: "Valorant",
            initials: "VAL",
            status: "Playing now",
            hours: 42,
            colors: [.pink, .red, .purple],
            favorite: true
        ),
        Game(
            name: "Overwatch 2",
            initials: "OW",
            status: "18h played",
            hours: 18,
            colors: [.yellow, .orange],
            favorite: true
        ),
        Game(
            name: "Fortnite",
            initials: "FN",
            status: "11h played",
            hours: 11,
            colors: [.purple, .blue, .cyan],
            favorite: false
        ),
        Game(
            name: "Rocket League",
            initials: "RL",
            status: "8h played",
            hours: 8,
            colors: [.blue, .indigo],
            favorite: true
        )
    ]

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
                    !searchedGames.isEmpty {

                    VStack(alignment: .leading, spacing: 16) {

                        Text("Recently played")
                            .font(.title2)
                            .fontWeight(.bold)

                        ForEach(searchedGames) { game in
                            recentlyPlayedRow(game: game)
                        }
                    }
                    .padding(.top, 8)
                }

                // Empty results message

                if filteredGames.isEmpty {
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
            .padding(20)
        }
        .foregroundColor(.white)
        .background(background.ignoresSafeArea())
        .preferredColorScheme(.dark)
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

            // Platform options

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

                        // UI placeholder for future integration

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

                // Clickable favorite heart

                Button {

                    if let index = games.firstIndex(where: {
                        $0.id == game.id
                    }) {
                        games[index].favorite.toggle()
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

// MARK: Xcode Preview

#Preview {
    DiscoverView()
}


