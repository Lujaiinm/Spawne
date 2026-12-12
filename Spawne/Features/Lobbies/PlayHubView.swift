//
//  PlayHubView.swift
//  Spawne
//
//  Created by Lujain Saleh on 29/11/2026.
// Editted By aesha Janahi on dec 3

import SwiftUI

struct PlayHubView: View {
    enum Destination {
        case gameLibrary, dailyDrop, rewards, bracket
    }

    private let onOpen: ((Destination) -> Void)?

    init(onOpen: ((Destination) -> Void)? = nil) {
        self.onOpen = onOpen
    }

    private struct Lobby: Identifiable {
        let name: String
        let game: String
        let category: String
        let region: String
        let members: Int
        let capacity: Int

        var id: String { name }
    }

    private let lobbies = [
        Lobby(name: "Squad Zero", game: "Valorant", category: "Competitive", region: "MENA", members: 4, capacity: 5),
        Lobby(name: "Late Night Queue", game: "Valorant", category: "Casual", region: "EU Central", members: 3, capacity: 5),
        Lobby(name: "Ranked Duos", game: "Rocket League", category: "Competitive", region: "MENA", members: 1, capacity: 2),
        Lobby(name: "Weekend Stack", game: "Overwatch 2", category: "Casual", region: "MENA", members: 3, capacity: 5)
    ]

    @ObservedObject private var dropStore = DropStore.shared
    @State private var showingLobbies = false
    @State private var search = ""
    @State private var category = "All"
    @State private var selectedLobby: Lobby?
    @State private var joinedLobbyID: String?
    @State private var isReady = false
    @State private var voiceMuted = false
    @State private var feedback: String?

    private let background = Color(red: 0.035, green: 0.035, blue: 0.05)
    private let card = Color(red: 0.075, green: 0.075, blue: 0.10)
    private let accent = Color(red: 0.43, green: 0.66, blue: 1)
    private let columns = [GridItem(.flexible()), GridItem(.flexible())]
    private let setupPhoto = URL(string: "https://images.unsplash.com/photo-1696710257827-75e2e5954059?fit=crop&w=900&q=82")

    private var filteredLobbies: [Lobby] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return lobbies.filter { lobby in
            (category == "All" || lobby.category == category) &&
            (query.isEmpty || "\(lobby.name) \(lobby.game) \(lobby.region)"
                .localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        page {
            hero

            NavigationLink {
                MajlisLobbyView()
            } label: {
                HStack {
                    Image(systemName: "person.2").foregroundStyle(.purple)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Enter the Gaming Majlis").font(.subheadline.bold())
                        Text("8 friends talking now · Arabic + English")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("LIVE").font(.caption2.bold()).foregroundStyle(.purple)
                }
                .padding(14)
                .background(.purple.opacity(0.14), in: RoundedRectangle(cornerRadius: 15))
            }
            .buttonStyle(.plain)

            LazyVGrid(columns: columns, spacing: 10) {
                tile("Game library", "4 games connected", icon: "books.vertical", color: .purple) {
                    open(.gameLibrary, title: "Game library")
                }
                tile("Find a lobby", "26 open near you", icon: "person.2", color: .cyan) {
                    selectedLobby = nil
                    showingLobbies = true
                }
                tile("Daily drop", "Streak: \(dropStore.streakCount) \(dropStore.streakCount == 1 ? "day" : "days")", icon: "bolt", color: accent) {
                    open(.dailyDrop, title: "Daily drop")
                }
                tile("Rewards", "\(dropStore.points.formatted()) SP", icon: "gift", color: .orange) {
                    open(.rewards, title: "Rewards")
                }
            }

            HStack {
                Text("This week").font(.headline)
                Spacer()
                Button("View bracket ›") {
                    open(.bracket, title: "Tournament bracket")
                }
                .font(.subheadline.bold())
                .tint(accent)
            }

            Button {
                open(.bracket, title: "Gulf Clash Championship")
            } label: {
                line("Gulf Clash Championship", "Qualifiers · Fri, 8:00 PM",
                     icon: "trophy", trailing: "REGISTERED", color: .orange)
            }
            .buttonStyle(.plain)

            Text("Recently played").font(.headline).padding(.top, 8)
            recent("Valorant", hours: "42h this month", color: .pink)
            recent("Overwatch 2", hours: "18h this month", color: .orange)
            recent("Fortnite", hours: "11h this month", color: .purple)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            heading("YOUR GAMING HUB", title: "Play")
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(background)
        }
        .navigationDestination(isPresented: $showingLobbies) {
            page {
                HStack(spacing: 12) {
                    Button {
                        if selectedLobby != nil {
                            selectedLobby = nil
                        } else {
                            showingLobbies = false
                        }
                    } label: {
                        Image(systemName: "arrow.left")
                            .frame(width: 42, height: 42)
                            .background(card, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back")

                    heading(
                        selectedLobby.map { "\($0.name) · \($0.game)".uppercased() } ?? "PLAY HUB",
                        title: "Find a lobby"
                    )
                }

                if let selectedLobby {
                    lobbyDetail(selectedLobby)
                } else {
                    lobbyList
                }
            }
        }
        .alert("Play Hub", isPresented: Binding(
            get: { feedback != nil },
            set: { if !$0 { feedback = nil } }
        )) {
            Button("OK", role: .cancel) { feedback = nil }
        } message: {
            Text(feedback ?? "")
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("●  3 FRIENDS PLAYING")
                .font(.caption2.bold()).tracking(1)
                .foregroundStyle(accent)
            Text("Ready up?").font(.largeTitle.bold())
            Text("Your Valorant squad has one open slot.")
                .font(.subheadline).foregroundStyle(.white.opacity(0.84))
            Button("Join squad ›") {
                selectedLobby = lobbies.first
                showingLobbies = true
            }
            .buttonStyle(.borderedProminent)
            .tint(accent)
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 265, alignment: .bottomLeading)
        .background {
            GeometryReader { area in
                ZStack {
                    LinearGradient(colors: [.purple.opacity(0.55), card],
                                   startPoint: .topTrailing, endPoint: .bottomLeading)
                    AsyncImage(url: setupPhoto) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Color.clear
                    }
                    .frame(width: area.size.width, height: area.size.height)
                    LinearGradient(colors: [.clear, .black.opacity(0.88)],
                                   startPoint: .top, endPoint: .bottom)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
    }

    private var lobbyList: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search lobbies or games", text: $search)
                    .textInputAutocapitalization(.never)
            }
            .padding(13)
            .background(card, in: RoundedRectangle(cornerRadius: 14))

            Picker("Lobby category", selection: $category) {
                ForEach(["All", "Competitive", "Casual"], id: \.self) { option in
                    Text(option).tag(option)
                }
            }
            .pickerStyle(.segmented)

            if filteredLobbies.isEmpty {
                Text("No matching lobbies.").foregroundStyle(.secondary)
            }

            ForEach(filteredLobbies) { lobby in
                Button {
                    selectedLobby = lobby
                } label: {
                    line(
                        lobby.name,
                        "\(lobby.game) · \(lobby.category) · \(lobby.region)",
                        icon: "person.2",
                        trailing: joinedLobbyID == lobby.id ? "JOINED" : "\(lobby.members)/\(lobby.capacity)",
                        color: .cyan
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func lobbyDetail(_ lobby: Lobby) -> some View {
        let joined = joinedLobbyID == lobby.id
        let squad = lobby.name == "Squad Zero"
            ? [("Nova", "Party leader"), ("Zayed", "Ready"), ("Maya", "Ready"), ("Omar", "Choosing agent")]
            : (0..<lobby.members).map { index in
                ("Player \(index + 1)", index == 0 ? "Party leader" : "Ready")
            }

        return VStack(alignment: .leading, spacing: 10) {
            if joined {
                Button {
                    voiceMuted.toggle()
                } label: {
                    line(
                        voiceMuted ? "Voice muted" : "Voice connected",
                        voiceMuted ? "Tap the microphone to unmute" : "Tap the microphone to mute",
                        icon: voiceMuted ? "mic.slash" : "mic",
                        trailing: voiceMuted ? "MUTED" : "LIVE",
                        color: .green
                    )
                }
                .buttonStyle(.plain)
            }

            Text("Team · \(lobby.members + (joined ? 1 : 0))/\(lobby.capacity)")
                .font(.headline).padding(.top, 8)

            ForEach(squad.indices, id: \.self) { index in
                line(squad[index].0, squad[index].1, icon: "person.crop.circle",
                     trailing: squad[index].1 == "Choosing agent" ? "◷" : "≋", color: accent)
            }

            if joined {
                line("You", isReady ? "Ready" : "In lobby",
                     icon: "person.crop.circle", trailing: "", color: accent)
            }

            ForEach(0..<max(0, lobby.capacity - lobby.members - (joined ? 1 : 0)), id: \.self) { _ in
                line("Open slot", "Available to join", icon: "plus", trailing: "", color: .gray)
            }

            Text("\(lobby.category)  ·  \(lobby.region)")
                .font(.footnote).foregroundStyle(.secondary)
                .padding(.vertical, 6)

            if joined {
                Button(isReady ? "Cancel ready" : "Ready up") { isReady.toggle() }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)

                Button("Leave lobby", role: .destructive) {
                    joinedLobbyID = nil
                    isReady = false
                    voiceMuted = false
                }
                .buttonStyle(.bordered)
            } else {
                Button("Join lobby") {
                    joinedLobbyID = lobby.id
                    isReady = false
                    voiceMuted = false
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
            }
        }
    }

    private func tile(
        _ title: String, _ detail: String, icon: String,
        color: Color, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                Image(systemName: icon)
                    .foregroundStyle(color)
                    .frame(width: 40, height: 40)
                    .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                Text(title).font(.subheadline.bold())
                Text(detail).font(.caption2).foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption2).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(card, in: RoundedRectangle(cornerRadius: 17))
            .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(.white.opacity(0.08)) }
        }
        .buttonStyle(.plain)
    }

    private func line(
        _ title: String, _ detail: String, icon: String,
        trailing: String, color: Color
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .frame(width: 37, height: 37)
                .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.bold())
                Text(detail).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Text(trailing).font(.caption2.bold()).foregroundStyle(accent)
        }
        .padding(11)
        .background(card, in: RoundedRectangle(cornerRadius: 15))
        .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(.white.opacity(0.08)) }
    }

    private func recent(_ name: String, hours: String, color: Color) -> some View {
        Button {
            open(.gameLibrary, title: "Game library")
        } label: {
            line(name, hours, icon: "gamecontroller", trailing: "›", color: color)
        }
        .buttonStyle(.plain)
    }

    private func heading(_ eyebrow: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(eyebrow).font(.caption2.bold()).tracking(1.5).foregroundStyle(.secondary)
            Text(title).font(.title2.bold())
        }
    }

    private func page<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14, content: content)
                .padding(16)
                .frame(maxWidth: 580)
                .frame(maxWidth: .infinity)
        }
        .background(background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .environment(\.colorScheme, .dark)
    }

    private func open(_ destination: Destination, title: String) {
        if let onOpen {
            onOpen(destination)
        } else {
            feedback = "\(title) opens through the shared app navigation."
        }
    }
}
