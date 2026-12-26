//
//  GameCatalogView.swift
//  Spawne
//
//  Created by Guest User on 26/12/2026.
//


import SwiftUI

struct GameCatalogView: View {

    @State private var games: [RAWGGame] = []
    @State private var searchText = ""
    @State private var isLoading = true
    @State private var errorMessage = ""

    @State private var addedGameIDs: Set<Int> = []
    @State private var libraryLoaded = false
    @State private var libraryError = ""

    @State private var selectedGameToAdd: RAWGGame?

    private let columns = [
        GridItem(.flexible()),
        GridItem(.flexible())
    ]

    var body: some View {

        ScrollView {

            VStack(alignment: .leading, spacing: 20) {

                VStack(alignment: .leading, spacing: 5) {

                    Text("DISCOVER NEW GAMES")
                        .font(.caption)
                        .tracking(2)
                        .foregroundColor(.gray)

                    Text("Game Catalog")
                        .font(.largeTitle)
                        .fontWeight(.bold)

                    Text("Explore games and discover your next favorite.")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                }

                HStack {

                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.gray)

                    TextField("Search games", text: $searchText)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .submitLabel(.search)
                        .onSubmit {
                            Task {
                                await loadGames()
                            }
                        }

                    if !searchText.isEmpty {

                        Button {
                            searchText = ""

                            Task {
                                await loadGames()
                            }

                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.gray)
                        }
                    }

                    Button("Search") {
                        Task {
                            await loadGames()
                        }
                    }
                    .foregroundColor(PT.highlight)
                }
                .padding()
                .background(PT.card)
                .cornerRadius(14)
                .disabled(isLoading)

                if !libraryError.isEmpty {

                    VStack(alignment: .leading, spacing: 8) {

                        Text(libraryError)
                            .font(.caption)
                            .foregroundColor(.red)

                        Button("Retry library connection") {
                            Task {
                                await loadLibrary()
                            }
                        }
                        .font(.caption)
                        .foregroundColor(PT.highlight)
                    }
                }

                if isLoading {

                    VStack(spacing: 12) {

                        ProgressView()
                            .tint(PT.highlight)

                        Text("Loading games...")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(40)

                } else if !errorMessage.isEmpty {

                    VStack(spacing: 12) {

                        Image(systemName: "exclamationmark.circle")
                            .font(.largeTitle)
                            .foregroundColor(.red)

                        Text(errorMessage)
                            .font(.subheadline)
                            .multilineTextAlignment(.center)
                            .foregroundColor(.gray)

                        Button("Try again") {
                            Task {
                                await loadGames()
                            }
                        }
                        .foregroundColor(PT.highlight)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(30)

                } else if games.isEmpty {

                    VStack(spacing: 12) {

                        Image(systemName: "gamecontroller")
                            .font(.largeTitle)
                            .foregroundColor(.gray)

                        Text("No games found")
                            .font(.headline)

                        Text("Try searching for another game.")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(30)

                } else {

                    LazyVGrid(columns: columns, spacing: 16) {

                        ForEach(games) { game in
                            gameCard(game)
                        }
                    }
                }

                Link(
                    "Game data provided by RAWG",
                    destination: URL(string: "https://rawg.io")!
                )
                .font(.caption)
                .foregroundColor(.gray)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            .padding(20)
            .padding(.bottom, 90)
        }
        .foregroundColor(.white)
        .background(PT.bg.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .navigationTitle("Game Catalog")
        .navigationBarTitleDisplayMode(.inline)

        .task {
            if games.isEmpty {
                await loadGames()
            }
        }

        .onAppear {
            Task {
                await loadLibrary()
            }
        }

        .sheet(item: $selectedGameToAdd) { game in

            AddGameSheet(game: game) {

                withAnimation(.easeInOut(duration: 0.2)) {
                    addedGameIDs.insert(game.id)
                }
            }
        }
    }

    @MainActor
    private func loadGames() async {

        guard !Task.isCancelled else { return }

        isLoading = true
        errorMessage = ""

        defer {
            isLoading = false
        }

        do {

            let results = try await RAWGService.shared.fetchGames(
                search: searchText
            )

            guard !Task.isCancelled else { return }

            games = results

        } catch {

            guard !Task.isCancelled else { return }

            games = []
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func loadLibrary() async {

        libraryLoaded = false
        libraryError = ""

        do {

            let ids = try await GameLibraryService.shared
                .fetchAddedGameIDs()

            guard !Task.isCancelled else { return }

            addedGameIDs = ids
            libraryLoaded = true

        } catch {

            guard !Task.isCancelled else { return }

            libraryError = error.localizedDescription
        }
    }

    private func gameCard(_ game: RAWGGame) -> some View {

        ZStack(alignment: .topTrailing) {

            NavigationLink {

                GameDetailsView(game: game)

            } label: {

                VStack(alignment: .leading, spacing: 8) {

                    Color.clear
                        .frame(height: 130)
                        .overlay {

                            AsyncImage(
                                url: URL(
                                    string: game.background_image ?? ""
                                )
                            ) { phase in

                                if let image = phase.image {

                                    image
                                        .resizable()
                                        .scaledToFill()

                                } else if phase.error != nil {

                                    gamePlaceholder

                                } else if game.background_image == nil {

                                    gamePlaceholder

                                } else {

                                    ProgressView()
                                        .tint(PT.highlight)
                                }
                            }
                        }
                        .clipped()
                        .background(PT.card)
                        .cornerRadius(14)
                        .contentShape(Rectangle())

                    Text(game.name)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundColor(.white)
                        .lineLimit(2)

                    Text(game.genres?.first?.name ?? "Game")
                        .font(.caption)
                        .foregroundColor(.gray)

                    HStack(spacing: 8) {

                        if let rating = game.rating, rating > 0 {

                            HStack(spacing: 4) {

                                Image(systemName: "star.fill")
                                    .foregroundColor(.yellow)

                                Text(String(format: "%.1f", rating))
                                    .foregroundColor(.gray)
                            }
                        }

                        if let released = game.released,
                           !released.isEmpty {

                            Text(String(released.prefix(4)))
                                .foregroundColor(.gray)
                        }
                    }
                    .font(.caption)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(PT.card)
                .cornerRadius(16)
            }
            .buttonStyle(.plain)

            libraryCornerButton(game)
                .padding(14)
        }
    }

    private func libraryCornerButton(
        _ game: RAWGGame
    ) -> some View {

        let isAdded = addedGameIDs.contains(game.id)

        return Button {
            guard libraryLoaded,
                  !addedGameIDs.contains(game.id) else {
                return
            }

            selectedGameToAdd = game
        } label: {

            ZStack {

                Circle()
                    .fill(
                        isAdded
                        ? Color.green
                        : Color.black.opacity(0.85)
                    )
                    .frame(width: 30, height: 30)

                if !libraryLoaded {

                    if !libraryError.isEmpty {

                        Image(systemName: "exclamationmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.gray)

                    } else {

                        ProgressView()
                            .tint(.white)
                            .scaleEffect(0.65)
                    }

                } else {

                    Image(systemName: isAdded ? "checkmark" : "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                }
            }
            .overlay {

                Circle()
                    .stroke(
                        isAdded
                        ? Color.green
                        : Color.white.opacity(0.15),
                        lineWidth: 1
                    )
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isAdded || !libraryLoaded)
        .accessibilityLabel(
            isAdded
            ? "\(game.name) is in your collection"
            : "Add \(game.name) to your collection"
        )
    }

    private var gamePlaceholder: some View {

        Image(systemName: "gamecontroller.fill")
            .font(.system(size: 35))
            .foregroundColor(.gray)
    }
}
