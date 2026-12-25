import SwiftUI
import FirebaseAuth
import FirebaseFirestore

struct PlayHubView: View {
    enum Destination {
        case gameLibrary, dailyDrop, rewards, bracket
    }

    @State private var activeDestination: Destination?

    private let service = LobbyService()
    @State private var rooms: [PartyLobby] = []
    @State private var uid: String?
    @State private var authHandle: AuthStateDidChangeListenerHandle?
    @State private var liveRooms: ListenerRegistration?
    @State private var session = UUID()
    @State private var busy = false
    @State private var loading = true
    @State private var lobbyError: String?
    @State private var mutedRoomID: String?
    @ObservedObject private var dropStore = DropStore.shared
    @State private var showingLobbies = false
    @State private var showingCreateLobby = false
    @State private var search = ""
    @State private var category = "All"
    @State private var selectedLobbyID: String?
    @State private var name = ""
    @State private var game = ""
    @State private var region = ""
    @State private var newCategory = "Casual"
    @State private var capacity = 5

    private var lobbies: [PartyLobby] { rooms }
    private var selectedLobby: PartyLobby? { lobbies.first { $0.id == selectedLobbyID } }
    private var joinedLobbyID: String? {
        guard let uid else { return nil }
        return lobbies.first { $0.members[uid] != nil }?.id
    }

    // Follows the equipped reward theme (Sprint 4 global theme fix).
    private var background: Color { PT.bg }
    private var card: Color { PT.card }
    private var accent: Color { PT.accent }
    private let columns = [GridItem(.flexible()), GridItem(.flexible())]
    private let setupPhoto = URL(string: "https://images.unsplash.com/photo-1696710257827-75e2e5954059?fit=crop&w=900&q=82")

    private var filteredLobbies: [PartyLobby] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return lobbies.filter { lobby in
            (category == "All" || lobby.category == category) &&
            (query.isEmpty || "\(lobby.name) \(lobby.game) \(lobby.region)"
                .localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        NavigationStack {
            hub.navigationDestination(item: $activeDestination) { destination in
                switch destination {
                case .gameLibrary:
                    DiscoverView()
                case .dailyDrop:
                    DailyDropView()
                case .rewards:
                    RewardsView()
                case .bracket:
                    TournamentView()
                }
            }
        }
        .onAppear { startListening() }
        .onDisappear { stopListening() }
    }

    private var hub: some View {
        page {
            hero

            NavigationLink {
                MajlisLobbyView()
            } label: {
                HStack {
                    Image(systemName: "person.2").foregroundStyle(.purple)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Enter the Gaming Majlis").font(.subheadline.bold())
                        Text("Browse community rooms and join the chat")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(14)
                .background(.purple.opacity(0.14), in: RoundedRectangle(cornerRadius: 15))
            }
            .buttonStyle(.plain)

            LazyVGrid(columns: columns, spacing: 10) {
                tile("Game library", "4 games connected", icon: "books.vertical", color: .purple) {
                    activeDestination = .gameLibrary
                }
                tile("Find a lobby", loading ? "Loading lobbies" : "\(lobbies.count) available", icon: "person.2", color: .cyan) {
                    selectedLobbyID = nil
                    showingLobbies = true
                }
                tile("Daily drop", dailyDropDetail, icon: dropStore.hasPlayedToday ? "checkmark.seal" : "bolt", color: accent) {
                    activeDestination = .dailyDrop
                }
                tile("Rewards", "\(dropStore.points.formatted()) SP · \(dropStore.streakShields) \(dropStore.streakShields == 1 ? "shield" : "shields")", icon: "gift", color: .orange) {
                    activeDestination = .rewards
                }
            }

            HStack {
                Text("This week").font(.headline)
                Spacer()
                Button("View bracket ›") {
                    activeDestination = .bracket
                }
                .font(.subheadline.bold())
                .tint(accent)
            }

            Button {
                activeDestination = .bracket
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
                        if selectedLobbyID != nil {
                            selectedLobbyID = nil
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

                if let error = lobbyError {
                    Text(error).foregroundStyle(.secondary)
                    Button("Retry") { connectRooms(Auth.auth().currentUser?.uid) }
                }
                if let selectedLobby {
                    lobbyDetail(selectedLobby)
                } else {
                    lobbyList
                }
            }
            .sheet(isPresented: $showingCreateLobby) { createLobbyForm }
        }
    }

    /// Shows at a glance whether today's Drop is still waiting.
    private var dailyDropDetail: String {
        let streak = "\(dropStore.streakCount)-day streak"
        return dropStore.hasPlayedToday ? "Done today · \(streak)" : "New Drop ready · \(streak)"
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("PARTY LOBBIES")
                .font(.caption2.bold()).tracking(1)
                .foregroundStyle(accent)
            Text("Ready up?").font(.largeTitle.bold())
            Text("Find a squad for your next game.")
                .font(.subheadline).foregroundStyle(.white.opacity(0.84))
            Button("Find a lobby ›") {
                selectedLobbyID = joinedLobbyID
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

            if loading {
                ProgressView("Loading lobbies")
            } else if uid == nil {
                Text("Sign in to create or join a lobby.").foregroundStyle(.secondary)
            } else {
                Button("Create lobby") {
                    showingCreateLobby = true
                }
                .buttonStyle(.borderedProminent)
                .disabled(joinedLobbyID != nil || busy)
            }

            if !loading && uid != nil && filteredLobbies.isEmpty {
                Text("No matching lobbies.").foregroundStyle(.secondary)
            }

            ForEach(filteredLobbies) { lobby in
                Button {
                    selectedLobbyID = lobby.id
                } label: {
                    line(
                        lobby.name,
                        "\(lobby.game) · \(lobby.category) · \(lobby.region)",
                        icon: "person.2",
                        trailing: joinedLobbyID == lobby.id ? "JOINED" : "\(lobby.members.count)/\(lobby.capacity)",
                        color: .cyan
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func startListening() {
        guard authHandle == nil else { return }
        authHandle = Auth.auth().addStateDidChangeListener { _, user in
            let id = user?.uid
            Task { @MainActor in
                guard authHandle != nil, Auth.auth().currentUser?.uid == id else { return }
                connectRooms(id)
            }
        }
    }

    private func stopListening() {
        if let authHandle { Auth.auth().removeStateDidChangeListener(authHandle) }
        authHandle = nil
        connectRooms(nil)
    }

    private func connectRooms(_ id: String?) {
        liveRooms?.remove()
        liveRooms = nil
        session = UUID()
        let token = session
        if uid != id {
            selectedLobbyID = nil
            mutedRoomID = nil
            showingCreateLobby = false
        }
        uid = id
        rooms = []
        busy = false
        loading = id != nil
        lobbyError = nil
        guard id != nil else { return }
        liveRooms = service.listenToLobbies { result in
            Task { @MainActor in
                guard session == token else { return }
                loading = false
                switch result {
                case .success(let latest): rooms = latest
                case .failure(let error): lobbyError = error.localizedDescription
                }
            }
        }
    }

    private var playerName: String {
        Auth.auth().currentUser?.displayName ?? ""
    }

    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        guard !busy, let uid, Auth.auth().currentUser?.uid == uid else { return }
        busy = true
        lobbyError = nil
        let token = session
        Task { @MainActor in
            defer { if session == token { busy = false } }
            do { try await action() }
            catch { if session == token { lobbyError = error.localizedDescription } }
        }
    }

    private func lobbyDetail(_ lobby: PartyLobby) -> some View {
        let me = uid.flatMap { lobby.members[$0] }
        let ready = me?.isReady == true

        return VStack(alignment: .leading, spacing: 10) {
            Text("Team · \(lobby.members.count)/\(lobby.capacity)")
                .font(.headline).padding(.top, 8)

            ForEach(lobby.members.keys.sorted(), id: \.self) { memberID in
                if let member = lobby.members[memberID] {
                    let role = memberID == lobby.ownerUID ? "Party leader · " : ""
                    line(memberID == uid ? "You" : member.name,
                         role + (member.isReady ? "Ready" : "In lobby"),
                         icon: "person.crop.circle", trailing: "", color: accent)
                }
            }

            ForEach(0..<max(0, lobby.capacity - lobby.members.count), id: \.self) { _ in
                line("Open slot", "Available to join", icon: "plus", trailing: "", color: .gray)
            }

            Text("\(lobby.category)  ·  \(lobby.region)")
                .font(.footnote).foregroundStyle(.secondary)
                .padding(.vertical, 6)

            if me != nil {
                Button(mutedRoomID == lobby.id ? "Clear mute status" : "Set mute status") {
                    mutedRoomID = mutedRoomID == lobby.id ? nil : lobby.id
                }
                .buttonStyle(.bordered)
                Button(ready ? "Cancel ready" : "Ready up") {
                    guard let id = lobby.id else { return }
                    perform { try await service.setReady(lobbyID: id, isReady: !ready) }
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)

                Button("Leave lobby", role: .destructive) {
                    guard let id = lobby.id else { return }
                    perform {
                        try await service.leaveLobby(id: id)
                        if selectedLobbyID == id { selectedLobbyID = nil }
                        mutedRoomID = nil
                    }
                }
                    .buttonStyle(.bordered)
            } else {
                Button(lobby.members.count >= lobby.capacity ? "Lobby full" : "Join lobby") {
                    guard let id = lobby.id else { return }
                    perform { try await service.joinLobby(id: id, playerName: playerName) }
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .disabled(joinedLobbyID != nil || lobby.members.count >= lobby.capacity)
            }
        }
        .disabled(busy || uid == nil)
    }

    private var createLobbyForm: some View {
        NavigationStack {
            Form {
                TextField("Lobby name", text: $name)
                TextField("Game", text: $game)
                TextField("Region", text: $region)
                Picker("Category", selection: $newCategory) {
                    Text("Casual").tag("Casual")
                    Text("Competitive").tag("Competitive")
                }
                Stepper("Capacity: \(capacity)", value: $capacity, in: 2...12)
                if let error = lobbyError {
                    Text(error).foregroundStyle(.secondary)
                }
                Button("Create and join") {
                    perform {
                        let id = try await service.createLobby(
                            name: name, game: game, category: newCategory, region: region,
                            capacity: capacity, playerName: playerName
                        )
                        selectedLobbyID = id
                        showingCreateLobby = false
                        name = ""
                        game = ""
                        region = ""
                    }
                }
                .disabled(busy || [name, game, region].contains {
                    $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                })
            }
            .navigationTitle("Create lobby")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showingCreateLobby = false }
                        .disabled(busy)
                }
            }
            .interactiveDismissDisabled(busy)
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
            activeDestination = .gameLibrary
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
}
