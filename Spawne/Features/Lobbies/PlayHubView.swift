//
//  PlayHubView.swift
//  Spawne
//
//  Created by Lujain Saleh on 29/11/2026.
// Editted By aesha Janahi on dec 3

import SwiftUI

struct PlayHubView: View {

    @State private var search = ""
    @State private var selectedFilter = "All"

    private let background = Color(red: 0.06, green: 0.06, blue: 0.09)
    private let card = Color(red: 0.09, green: 0.11, blue: 0.15)
    private let purple = Color(red: 0.42, green: 0.17, blue: 0.85)
    private let turquoise = Color(red: 0, green: 0.90, blue: 0.82)

    struct Lobby: Identifiable {
        let id = UUID()
        let title: String
        let game: String
        let category: String
        let host: String
        let players: Int
        let capacity: Int
        let icon: String
    }

    private let lobbies = [
        Lobby(title: "Ranked Grind",
              game: "Valorant",
              category: "Competitive",
              host: "Zayed",
              players: 3, capacity: 5,
              icon: "scope"),

        Lobby(title: "Late Night Squad",
              game: "Warzone",
              category: "Casual",
              host: "Maya",
              players: 2, capacity: 4,
              icon: "gamecontroller.fill"),

        Lobby(title: "Weekend Rush",
              game: "Rocket League",
              category: "Competitive",
              host: "Omar",
              players: 4, capacity: 6,
              icon: "car.fill"),

        Lobby(title: "Chill & Play",
              game: "Minecraft",
              category: "Casual",
              host: "Sara",
              players: 3, capacity: 8,
              icon: "cube.fill")
    ]

    @State private var joinedLobbies: Set<UUID> = []

    private var filteredLobbies: [Lobby] {
        lobbies.filter { lobby in
            let matchesSearch = search.isEmpty ||
                lobby.title.localizedCaseInsensitiveContains(search) ||
                lobby.game.localizedCaseInsensitiveContains(search)

            let matchesFilter = selectedFilter == "All" ||
                lobby.category == selectedFilter

            return matchesSearch && matchesFilter
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                background.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {

                        Text("Play Hub")
                            .font(.largeTitle.bold())

                        Text("Find your squad. Make your next move.")
                            .font(.subheadline)
                            .foregroundStyle(.gray)

                        majlisCard

                        searchBar

                        filterBar

                        HStack {
                            Text("Active Lobbies")
                                .font(.headline)

                            Spacer()

                            Text("\(filteredLobbies.count) Available")
                                .font(.caption)
                                .foregroundStyle(turquoise)
                        }

                        if filteredLobbies.isEmpty {
                            Text("No lobbies found")
                                .foregroundStyle(.gray)
                                .frame(maxWidth: .infinity)
                                .padding(25)
                        }

                        ForEach(filteredLobbies) { lobby in
                            lobbyCard(lobby)
                        }
                    }
                    .padding(16)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
        .tint(purple)
    }

    private var majlisCard: some View {
        VStack(alignment: .leading, spacing: 14) {

            HStack {
                Image(systemName: "person.3.fill")

                Text("SOCIAL LOUNGE")
                    .font(.caption.bold())
            }
            .foregroundStyle(turquoise)

            Text("The Majlis")
                .font(.title2.bold())

            Text("Hang out, meet friends and get your squad together.")
                .font(.subheadline)
                .foregroundStyle(.gray)

            NavigationLink {
                MajlisLobbyView()
            } label: {
                HStack {
                    Text("Enter Majlis")
                        .fontWeight(.semibold)

                    Spacer()

                    Image(systemName: "arrow.right")
                }
                .foregroundStyle(.white)
                .padding(14)
                .background(purple)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(18)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private var searchBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.gray)

            TextField("Search games or lobbies", text: $search)
                .autocorrectionDisabled()

            if !search.isEmpty {
                Button {
                    search = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.gray)
                }
            }
        }
        .padding(15)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var filterBar: some View {
        HStack(spacing: 8) {
            ForEach(["All", "Casual", "Competitive"],
                    id: \.self) { filter in

                Button {
                    selectedFilter = filter
                } label: {
                    Text(filter)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            selectedFilter == filter ? purple : card
                        )
                        .clipShape(Capsule())
                        .foregroundStyle(.white)
                }
            }
        }
    }

    private func lobbyCard(_ lobby: Lobby) -> some View {

        let joined = joinedLobbies.contains(lobby.id)

        return VStack(alignment: .leading, spacing: 14) {

            HStack(spacing: 12) {
                Image(systemName: lobby.icon)
                    .font(.title2)
                    .foregroundStyle(turquoise)
                    .frame(width: 50, height: 50)
                    .background(turquoise.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 5) {
                    Text(lobby.title)
                        .font(.headline)

                    Text(lobby.game)
                        .font(.subheadline)
                        .foregroundStyle(.gray)
                }

                Spacer()

                Text(lobby.category)
                    .font(.caption)
                    .padding(8)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Capsule())
            }

            Divider()

            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Label(
                        "\(lobby.players + (joined ? 1 : 0))/\(lobby.capacity) Players",
                        systemImage: "person.2.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(turquoise)

                    Text("Hosted by \(lobby.host)")
                        .font(.caption)
                        .foregroundStyle(.gray)
                }

                Spacer()

                Button {
                    if joined {
                        joinedLobbies.remove(lobby.id)
                    } else {
                        joinedLobbies.insert(lobby.id)
                    }
                } label: {
                    Text(joined ? "Leave" : "Join Lobby")
                        .font(.subheadline.bold())
                        .foregroundStyle(joined ? turquoise : .white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(
                            joined ? turquoise.opacity(0.15) : purple
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .padding(16)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

#Preview {
    PlayHubView()
}
