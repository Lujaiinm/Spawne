//
//  GameDetailsView.swift
//  Spawne
//
//  Created by Guest User on 26/12/2026.
//

import SwiftUI

struct GameDetailsView: View {

    let game: RAWGGame

    @State private var details: RAWGGameDetails?
    @State private var isLoading = true
    @State private var isInLibrary = false
    @State private var libraryLoaded = false

    @State private var errorMessage = ""
    @State private var libraryError = ""

    @State private var showAddGameSheet = false

    var body: some View {

        ScrollView {

            VStack(alignment: .leading, spacing: 22) {

                gameCover

                Text(game.name)
                    .font(.largeTitle)
                    .fontWeight(.bold)

                HStack(spacing: 16) {

                    if let rating = details?.rating ?? game.rating,
                       rating > 0 {

                        Label(
                            "\(String(format: "%.1f", rating))/5",
                            systemImage: "star.fill"
                        )
                        .foregroundColor(.yellow)
                    }

                    if let released = details?.released ?? game.released,
                       !released.isEmpty {

                        Label(
                            String(released.prefix(4)),
                            systemImage: "calendar"
                        )
                        .foregroundColor(.gray)
                    }
                }
                .font(.subheadline)

                libraryButton

                if !libraryError.isEmpty {

                    Text(libraryError)
                        .font(.caption)
                        .foregroundColor(.red)

                    if !libraryLoaded {

                        Button("Retry library connection") {
                            Task {
                                await loadLibraryStatus()
                            }
                        }
                        .foregroundColor(PT.highlight)
                    }
                }

                if isLoading {

                    VStack(spacing: 12) {

                        ProgressView()
                            .tint(PT.highlight)

                        Text("Loading game details...")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(30)

                } else if !errorMessage.isEmpty {

                    VStack(spacing: 12) {

                        Image(systemName: "exclamationmark.circle")
                            .font(.largeTitle)
                            .foregroundColor(.red)

                        Text(errorMessage)
                            .font(.caption)
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)

                        Button("Try again") {
                            Task {
                                await loadDetails()
                            }
                        }
                        .foregroundColor(PT.highlight)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(20)

                } else if let details = details {

                    aboutSection(details)

                    informationSection(details)

                    platformsSection(details)

                    if let website = details.website,
                       let url = URL(string: website),
                       let scheme = url.scheme,
                       ["http", "https"].contains(scheme.lowercased()) {

                        Link(destination: url) {

                            HStack {

                                Image(systemName: "globe")

                                Text("Official Website")
                                    .fontWeight(.semibold)

                                Spacer()

                                Image(systemName: "arrow.up.right")
                            }
                            .padding()
                            .background(PT.card)
                            .cornerRadius(14)
                            .foregroundColor(PT.highlight)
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
        .navigationTitle("Game Details")
        .navigationBarTitleDisplayMode(.inline)

        .task {
            await loadDetails()
        }

        .task {
            await loadLibraryStatus()
        }

        .sheet(isPresented: $showAddGameSheet) {

            AddGameSheet(game: game) {

                isInLibrary = true
                libraryError = ""
            }
        }
    }

    private var gameCover: some View {

        Color.clear
            .frame(height: 220)
            .overlay {

                AsyncImage(
                    url: URL(
                        string: details?.background_image
                        ?? game.background_image
                        ?? ""
                    )
                ) { phase in

                    if let image = phase.image {

                        image
                            .resizable()
                            .scaledToFill()

                    } else {

                        ZStack {

                            LinearGradient(
                                colors: [.purple, .blue],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )

                            Image(systemName: "gamecontroller.fill")
                                .font(.system(size: 50))
                                .foregroundColor(.white)
                        }
                    }
                }
            }
            .clipped()
            .cornerRadius(20)
    }

    private var libraryButton: some View {

        Button {

            showAddGameSheet = true

        } label: {

            HStack(spacing: 10) {

                if !libraryLoaded && libraryError.isEmpty {

                    ProgressView()
                        .tint(.white)

                    Text("Checking your collection...")

                } else if !libraryLoaded {

                    Image(systemName: "exclamationmark.circle")

                    Text("Collection unavailable")

                } else {

                    Image(
                        systemName: isInLibrary
                        ? "checkmark.circle.fill"
                        : "plus.circle.fill"
                    )

                    Text(
                        isInLibrary
                        ? "In your collection"
                        : "Add Game"
                    )
                }
            }
            .font(.subheadline)
            .fontWeight(.semibold)
            .frame(maxWidth: .infinity)
            .padding(16)
            .background(
                isInLibrary
                ? Color.green
                : PT.accent
            )
            .foregroundColor(.white)
            .cornerRadius(14)
        }
        .buttonStyle(.plain)
        .disabled(isInLibrary || !libraryLoaded)
    }

    private func aboutSection(
        _ details: RAWGGameDetails
    ) -> some View {

        VStack(alignment: .leading, spacing: 12) {

            Text("About")
                .font(.title2)
                .fontWeight(.bold)

            Text(
                details.description_raw?.isEmpty == false
                ? details.description_raw ?? ""
                : "No description available."
            )
            .font(.subheadline)
            .foregroundColor(.gray)
            .lineSpacing(5)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func informationSection(
        _ details: RAWGGameDetails
    ) -> some View {

        VStack(alignment: .leading, spacing: 14) {

            Text("Game Information")
                .font(.title2)
                .fontWeight(.bold)

            VStack(spacing: 16) {

                informationRow(
                    title: "Release date",
                    value: details.released ?? "Unknown",
                    icon: "calendar"
                )

                Divider()

                informationRow(
                    title: "Genres",
                    value: details.genres?
                        .map { $0.name }
                        .joined(separator: ", ") ?? "Unknown",
                    icon: "square.grid.2x2"
                )

                Divider()

                informationRow(
                    title: "Developers",
                    value: details.developers?
                        .map { $0.name }
                        .joined(separator: ", ") ?? "Unknown",
                    icon: "person.2"
                )

                Divider()

                informationRow(
                    title: "Publishers",
                    value: details.publishers?
                        .map { $0.name }
                        .joined(separator: ", ") ?? "Unknown",
                    icon: "building.2"
                )

                Divider()

                informationRow(
                    title: "Age rating",
                    value: details.esrb_rating?.name
                        ?? "Not available",
                    icon: "person.crop.circle"
                )

                Divider()

                informationRow(
                    title: "Metacritic",
                    value: details.metacritic.map {
                        "\($0)/100"
                    } ?? "Not available",
                    icon: "chart.bar"
                )

                Divider()

                informationRow(
                    title: "Number of ratings",
                    value: details.ratings_count.map {
                        $0.formatted()
                    } ?? "Not available",
                    icon: "star.bubble"
                )
            }
            .padding(16)
            .background(PT.card)
            .cornerRadius(16)
        }
    }

    private func informationRow(
        title: String,
        value: String,
        icon: String
    ) -> some View {

        HStack(alignment: .top, spacing: 12) {

            Image(systemName: icon)
                .foregroundColor(PT.highlight)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 5) {

                Text(title)
                    .font(.caption)
                    .foregroundColor(.gray)

                Text(value.isEmpty ? "Not available" : value)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()
        }
    }

    private func platformsSection(
        _ details: RAWGGameDetails
    ) -> some View {

        VStack(alignment: .leading, spacing: 14) {

            Text("Available Platforms")
                .font(.title2)
                .fontWeight(.bold)

            if let platforms = details.platforms,
               !platforms.isEmpty {

                LazyVGrid(
                    columns: [
                        GridItem(.flexible()),
                        GridItem(.flexible())
                    ],
                    spacing: 10
                ) {

                    ForEach(
                        platforms,
                        id: \.platform.id
                    ) { entry in

                        HStack(spacing: 8) {

                            Image(systemName: "gamecontroller")
                                .foregroundColor(PT.highlight)

                            Text(entry.platform.name)
                                .font(.caption)
                                .fontWeight(.medium)

                            Spacer(minLength: 0)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity)
                        .background(PT.card)
                        .cornerRadius(10)
                    }
                }

            } else {

                Text("Platform information is unavailable.")
                    .font(.caption)
                    .foregroundColor(.gray)
            }
        }
    }

    @MainActor
    private func loadDetails() async {

        isLoading = true
        errorMessage = ""

        defer {
            isLoading = false
        }

        do {

            let result = try await RAWGService.shared
                .fetchGameDetails(gameId: game.id)

            guard !Task.isCancelled else { return }

            details = result

        } catch {

            guard !Task.isCancelled else { return }

            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func loadLibraryStatus() async {

        libraryLoaded = false
        libraryError = ""

        do {

            let ids = try await GameLibraryService.shared
                .fetchAddedGameIDs()

            guard !Task.isCancelled else { return }

            isInLibrary = ids.contains(game.id)
            libraryLoaded = true

        } catch {

            guard !Task.isCancelled else { return }

            libraryError = error.localizedDescription
        }
    }
}
