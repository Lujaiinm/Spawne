import SwiftUI
import FirebaseAuth
import FirebaseFirestore

struct PlayHubView: View {
    var friend: FriendPlayer? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var leaving: PartyLobby?
    enum Destination {
        case gameLibrary, dailyDrop, rewards, bracket
    }

    @State private var activeDestination: Destination?
    @State private var featuredTournament: TournamentModel?

    private let service = LobbyService()
    private let sync = PlayerSync.shared
    private enum BrowserTab: String, CaseIterable { case all = "All", gaming = "Gaming", majlis = "Majlis" }
    @State private var browserTab: BrowserTab = .all
    @State private var communityRooms: [MajlisRoom] = []
    @State private var communityListener: ListenerRegistration?
    @State private var communityError: String?
    @State private var rooms: [PartyLobby] = []
    @State private var uid: String?
    @State private var authHandle: AuthStateDidChangeListenerHandle?
    @State private var liveRooms: ListenerRegistration?
    @State private var gameCount: Int?
    @State private var gameCountListener: ListenerRegistration?
    @State private var gameCountError = false
    @State private var session = UUID()
    @State private var busy = false
    @State private var loading = true
    @State private var lobbyError: String?
    /// True if the lobby list failed to load. A failed Join only sets lobbyError.
    @State private var listFailed = false
    @State private var mutedRoomID: String?
    @ObservedObject private var dropStore = DropStore.shared
    @ObservedObject private var reminders = StreakReminderService.shared
    @State private var showingLobbies = false
    @State private var openedFromHub = false
    @State private var majlisFromHub: MajlisDestination?
    @State private var showingCreateLobby = false
    @State private var showingPreferences = false
    @State private var showingSetup = false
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
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
    private let setupPhoto = URL(string: "https://images.unsplash.com/photo-1696710257827-75e2e5954059?fit=crop&w=900&q=82")

    private var filteredLobbies: [PartyLobby] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = lobbies.filter { lobby in
            (browserTab != .gaming || category == "All" || lobby.category == category) &&
            (query.isEmpty || "\(lobby.name) \(lobby.game) \(lobby.region)"
                .localizedCaseInsensitiveContains(query))
        }
        guard let joinedLobbyID, let current = matches.first(where: { $0.id == joinedLobbyID }) else { return matches }
        return [current] + matches.filter { $0.id != joinedLobbyID }
    }

    var body: some View {
        NavigationStack {
            if let friend {
                friendLobby(friend)
            } else {
                hub.navigationDestination(item: $activeDestination) { destination in
                    switch destination {
                    case .gameLibrary:
                        DiscoverView()
                    case .dailyDrop:
                        DailyDropView()
                    case .rewards:
                        RewardsView()
                    case .bracket:
                        TournamentView(initialTournamentID: featuredTournament?.id)
                    }
                }
                .navigationDestination(item: $majlisFromHub) { MajlisLobbyView(initialRoom: $0) }
            }
        }
        .sheet(isPresented: $showingCreateLobby, onDismiss: {
            if !listFailed { lobbyError = nil }
        }) { createLobbyForm }
        .sheet(isPresented: $showingPreferences) {
            NavigationStack {
                EditPreferencesView(preferences: sync.preferences)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showingPreferences = false }
                        }
                    }
            }
        }
        .fullScreenCover(isPresented: $showingSetup) {
            if let id = Auth.auth().currentUser?.uid {
                WelcomeSetupView(userID: id) {
                    sync.setupFinished()
                    showingSetup = false
                }
            }
        }
        // Only opens setup. A profile reload must not close it while the player is typing.
        .task(id: shouldOpenSetup) {
            guard shouldOpenSetup else { return }
            // Gives an alert that was just closed time to go away first.
            try? await Task.sleep(for: .seconds(0.5))
            if !Task.isCancelled { showingSetup = true }
        }
        .onChange(of: showingLobbies) { _, isShowing in
            guard !isShowing else { return }
            openedFromHub = false
            selectedLobbyID = nil
        }
        .confirmationDialog("Leave \(leaving?.name ?? "this lobby")?", isPresented: Binding(
            get: { leaving != nil }, set: { if !$0 { leaving = nil } }
        ), titleVisibility: .visible, presenting: leaving) { room in
            Button("Leave lobby", role: .destructive) {
                guard let id = room.id else { return }
                perform {
                    try await service.leaveLobby(id: id)
                    if selectedLobbyID == id { selectedLobbyID = nil }
                    mutedRoomID = nil
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { room in
            Text(room.members.count == 1 ? "You’re the last player. Leaving closes the lobby." : "You’ll lose access to this party’s chat.")
        }
        .onChange(of: showingLobbies) { _, _ in watchMajlis() }
        .onChange(of: reminders.openCount, initial: true) { _, _ in
            if friend == nil, reminders.takeOpenRequest() { activeDestination = .dailyDrop }
        }
        .onAppear { startListening() }
        .onDisappear { stopListening() }
    }

    /// Waits for the Daily Drop alert to close, because iOS will not show setup on top of it.
    private var shouldOpenSetup: Bool {
        friend == nil && uid != nil && sync.needsSetup && dropStore.issue == nil
    }

    private func friendLobby(_ player: FriendPlayer) -> some View {
        page {
            HStack {
                Text("\(player.name)’s lobby").font(.title2.bold())
                Spacer()
                Button("Done") { dismiss() }.frame(minWidth: 44, minHeight: 44)
            }
            if loading {
                ProgressView("Finding lobby…")
            } else if let error = lobbyError {
                Text(error).foregroundStyle(PT.danger)
                Button("Retry") { connectRooms(Auth.auth().currentUser?.uid) }
            } else if let room = rooms.first(where: { $0.members[player.id] != nil }) {
                heading(room.game, title: room.name)
                lobbyDetail(room)
            } else {
                ContentUnavailableView("No current lobby", systemImage: "gamecontroller",
                    description: Text("\(player.name) isn’t in a gaming lobby. Message them to arrange a game."))
            }
        }
    }

    private var libraryDetail: String {
        if gameCountError { return "Open library to retry" }
        guard let gameCount else { return "Loading…" }
        return gameCount == 1 ? "1 game in library" : "\(gameCount) games in library"
    }

    private func observeGameCount(_ id: String?, token: UUID) {
        gameCountListener?.remove()
        gameCountListener = nil
        gameCount = nil
        gameCountError = false
        guard let id, friend == nil else { return }
        gameCountListener = DiscoverView.Game.libraryQuery(for: id).addSnapshotListener { snapshot, error in
            let count = snapshot.map { DiscoverView.Game.ownedGames(from: $0).count }
            Task { @MainActor in
                guard session == token, Auth.auth().currentUser?.uid == id else { return }
                gameCount = count
                gameCountError = error != nil
            }
        }
    }

    private var hub: some View {
        page {
            hero

            if uid != nil, !loading, !listFailed, sync.isLoaded {
                RecommendedLobbiesView(
                    lobbies: lobbies,
                    joinedLobby: lobbies.first { $0.id == joinedLobbyID },
                    preferences: sync.preferences,
                    onOpen: openFromHub,
                    onCreate: createFromHub,
                    onEditPreferences: { showingPreferences = true },
                    onOpenMajlis: { majlisFromHub = $0 }
                )
            }

            LazyVGrid(columns: columns, spacing: 10) {
                tile("Game library", libraryDetail, icon: "books.vertical", color: .purple) {
                    activeDestination = .gameLibrary
                }
                tile("Daily drop", dailyDropDetail, icon: dropStore.hasPlayedToday ? "checkmark.seal" : "bolt", color: accent) {
                    activeDestination = .dailyDrop
                }
                tile("Rewards", "\(dropStore.points.formatted()) SP · \(dropStore.streakShields) \(dropStore.streakShields == 1 ? "shield" : "shields")", icon: "gift", color: .orange) {
                    activeDestination = .rewards
                }
            }

            Text("Competition").font(.headline)

            Button {
                activeDestination = .bracket
            } label: {
                if let featuredTournament {
                    HStack(spacing: 12) {
                        TournamentThumbnail(event: featuredTournament)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Tournaments").font(.headline)
                            Text(featuredTournament.title).font(.subheadline).foregroundStyle(PT.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(PT.textSecondary)
                    }
                    .padding(12)
                    .ptCard(radius: 16)
                } else {
                    line("Tournaments", "View events, brackets and your registration",
                         icon: "trophy", trailing: "›", color: .orange)
                }
            }
            .buttonStyle(.plain)

            Text("Explore games").font(.headline).padding(.top, 8)
            LazyVGrid(columns: columns, spacing: 10) {
                gameTile("Valorant", color: .pink)
                gameTile("Overwatch 2", color: .orange)
                gameTile("Fortnite", color: .purple)
            }
        }
        .task(id: uid) {
            guard uid != nil else {
                featuredTournament = nil
                return
            }
            do {
                for try await events in ProfileAndTournamentService.shared.observeTournaments() {
                    guard !Task.isCancelled else { return }
                    featuredTournament = TournamentModel.featured(in: events)
                }
            } catch {
                if !Task.isCancelled { featuredTournament = nil }
            }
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
                        if selectedLobbyID != nil, !openedFromHub {
                            selectedLobbyID = nil
                        } else {
                            showingLobbies = false
                        }
                    } label: {
                        Image(systemName: "arrow.left")
                            .frame(width: 44, height: 44)
                            .background(card, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back")

                    heading(selectedLobby.map { "\($0.game) · \($0.category)".uppercased() } ?? "PLAY HUB",
                            title: selectedLobby?.name ?? "Find a lobby")
                }

                if listFailed || lobbyError != nil, browserTab != .majlis {
                    Text(lobbyError ?? "Couldn’t load lobbies.").foregroundStyle(.secondary)
                    Button("Retry") { connectRooms(Auth.auth().currentUser?.uid) }
                }
                if let selectedLobby {
                    lobbyDetail(selectedLobby)
                } else {
                    lobbyList
                }
            }
        }
    }

    private func openFromHub(_ lobby: PartyLobby) {
        // Same reset as "Find a lobby". On the Majlis tab this lobby's errors would be hidden.
        browserTab = .all
        category = "All"
        search = ""
        lobbyError = nil
        selectedLobbyID = lobby.id
        openedFromHub = true
        showingLobbies = true
    }

    private func createFromHub() {
        if game.isEmpty { game = sync.preferences.games.first ?? "" }
        if region.isEmpty { region = sync.preferences.region }
        lobbyError = nil
        showingCreateLobby = true
    }

    /// Shows at a glance whether today's Drop is still waiting.
    private var dailyDropDetail: String {
        let streak = "\(dropStore.streakCount)-day streak"
        return dropStore.hasPlayedToday ? "Done today · \(streak)" : "New Drop ready · \(streak)"
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Ready up?").font(.largeTitle.bold())
            Text("Find a squad or settle in for a chat.")
                .font(.subheadline).foregroundStyle(.white.opacity(0.84))
            if lobbyError == nil {
                Text(loading ? "Loading lobbies" : "\(lobbies.count) gaming \(lobbies.count == 1 ? "lobby" : "lobbies") available")
                    .font(.caption.bold())
            }
            Button {
                selectedLobbyID = nil
                category = "All"
                browserTab = .all
                search = ""
                showingLobbies = true
            } label: {
                HStack(spacing: 6) {
                    Text("Find a lobby")
                    Image(systemName: "arrow.right")
                        .font(.caption.bold())
                }
                .font(.footnote.bold())
                .foregroundStyle(Color(spawneHex: "21192B"))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.white, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Browse all gaming and Majlis rooms")
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 185, alignment: .bottomLeading)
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
                    LinearGradient(colors: [Color(red: 0.12, green: 0.06, blue: 0.22), .purple.opacity(0.24)],
                                   startPoint: .leading, endPoint: .trailing)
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
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44) }
                        .accessibilityLabel("Clear search")
                }
            }
            .padding(13)
            .background(card, in: RoundedRectangle(cornerRadius: 14))

            Picker("Lobby type", selection: $browserTab) {
                ForEach(BrowserTab.allCases, id: \.self) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)

            if uid == nil {
                Text("Sign in to create or join a lobby.").foregroundStyle(.secondary)
            } else {
                if browserTab != .majlis { gamingRows }
                if browserTab != .gaming { majlisRows }
            }
        }
    }

    private func gameColor(_ title: String) -> Color {
        switch title.lowercased() {
        case "valorant": return .pink
        case "overwatch 2", "overwatch": return .orange
        case "fortnite": return .purple
        default: return accent
        }
    }

    private var gamingRows: some View {
        let games = filteredLobbies
        return VStack(alignment: .leading, spacing: 10) {
            if browserTab == .gaming {
                Picker("Lobby category", selection: $category) {
                    ForEach(["All", "Competitive", "Casual"], id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            HStack {
                Text("Gaming").font(.headline)
                Spacer()
                Button {
                    lobbyError = nil
                    showingCreateLobby = true
                } label: {
                    Label("Create lobby", systemImage: "plus").padding(.horizontal, 12).frame(minHeight: 44)
                        .background(accent.opacity(0.16), in: Capsule())
                }
                .accessibilityLabel("Create lobby")
                .disabled(joinedLobbyID != nil || busy || loading || listFailed)
            }
            .font(.subheadline.bold()).tint(accent)

            if loading {
                ProgressView("Loading lobbies")
            } else if games.isEmpty && !listFailed {
                Text(search.isEmpty && category == "All" ? "No gaming lobbies yet. Create one to start a party." : "No matching gaming lobbies. Try another game or filter.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(games) { lobby in
                Button {
                    openedFromHub = false
                    selectedLobbyID = lobby.id
                } label: {
                    line(lobby.name, "\(lobby.game) · \(lobby.category) · \(lobby.region)",
                         icon: "gamecontroller.fill",
                         trailing: joinedLobbyID == lobby.id ? "JOINED" : "\(lobby.members.count)/\(lobby.capacity)",
                         color: gameColor(lobby.game))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var majlisRows: some View {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = MajlisDestination.allCases.filter { destination in
            query.isEmpty || "\(destination.chatTitle) \(destination.chatTopic) Majlis"
                .localizedCaseInsensitiveContains(query)
        }.sorted { left, right in
            let mine = isMyMajlis(left)
            let theirs = isMyMajlis(right)
            return mine && !theirs
        }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Majlis").font(.headline).foregroundStyle(MajlisPalette.gold)
                Spacer()
                if browserTab == .all && query.isEmpty && matches.count > 2 {
                    Button("See all") { browserTab = .majlis }
                        .font(.subheadline.bold()).tint(MajlisPalette.gold)
                }
            }
            if let communityError {
                Text(communityError).font(.footnote).foregroundStyle(.secondary)
                Button("Retry Majlis") { watchMajlis() }
            }
            if matches.isEmpty {
                Text("No matching Majlis rooms.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(Array(matches.prefix(browserTab == .all && query.isEmpty ? 2 : matches.count)), id: \.rawValue) { destination in
                NavigationLink {
                    MajlisLobbyView(initialRoom: destination)
                } label: {
                    line(destination.chatTitle, destination.chatTopic,
                         icon: "cup.and.saucer.fill", trailing: occupancy(destination),
                         color: MajlisPalette.gold)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 6)
    }

    private func isMyMajlis(_ destination: MajlisDestination) -> Bool {
        guard let uid else { return false }
        return communityRooms.contains { $0.id == destination.rawValue && $0.members[uid] != nil }
    }

    private func occupancy(_ destination: MajlisDestination) -> String {
        guard let uid, let room = communityRooms.first(where: { $0.id == destination.rawValue }) else {
            return "›"
        }
        return room.members[uid] == nil ? "\(room.members.count)/\(room.capacity)" : "JOINED"
    }

    private func watchMajlis() {
        communityListener?.remove()
        communityListener = nil
        communityRooms = []
        communityError = nil
        guard showingLobbies, let uid else { return }
        let token = session
        communityListener = MajlisService().listenToRooms { result in
            Task { @MainActor in
                guard token == session, showingLobbies, Auth.auth().currentUser?.uid == uid else { return }
                switch result {
                case .success(let latest):
                    communityRooms = latest
                    communityError = nil
                case .failure(let error):
                    communityError = error.localizedDescription
                }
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
        observeGameCount(id, token: token)
        watchMajlis()
        rooms = []
        busy = false
        loading = id != nil
        lobbyError = nil
        listFailed = false
        guard id != nil else { return }
        liveRooms = service.listenToLobbies { result in
            Task { @MainActor in
                guard session == token else { return }
                loading = false
                switch result {
                case .success(let latest):
                    listFailed = false
                    rooms = latest
                    if let selectedLobbyID, !latest.contains(where: { $0.id == selectedLobbyID }) {
                        self.selectedLobbyID = nil
                    }
                case .failure(let error):
                    listFailed = true
                    lobbyError = error.localizedDescription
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
                    PublicPlayerProfileLink(playerID: memberID, name: member.name) {
                        line(memberID == uid ? "You" : member.name,
                             role + (member.isReady ? "Ready" : "In lobby"),
                             icon: member.isReady ? "checkmark.circle.fill" : "person.crop.circle",
                             trailing: memberID == uid ? "" : "›", color: member.isReady ? readyGreen : accent)
                    }
                }
            }

            ForEach(0..<max(0, lobby.capacity - lobby.members.count), id: \.self) { _ in
                line("Open slot", "Available to join", icon: "plus", trailing: "", color: .gray)
            }

            Text("\(lobby.category)  ·  \(lobby.region)")
                .font(.footnote).foregroundStyle(.secondary)
                .padding(.vertical, 6)

            if busy { ProgressView("Updating lobby…") }
            if let me, let id = lobby.id, let uid {
                lobbyControls(lobby, ready: ready)
                PartyChat(roomID: id, uid: uid, senderName: me.name)
                    .id(id + ":" + uid)
            } else if let joinedLobbyID {
                Text("Leave your current lobby to join this one.").font(.footnote).foregroundStyle(.secondary)
                if friend == nil {
                    Button("Return to my lobby") { selectedLobbyID = joinedLobbyID }
                        .buttonStyle(.bordered).tint(accent)
                } else if let current = rooms.first(where: { $0.id == joinedLobbyID }) {
                    Button("Leave \(current.name)", role: .destructive) { leaving = current }
                        .buttonStyle(.bordered).controlSize(.large)
                }
            } else {
                Button(lobby.members.count >= lobby.capacity ? "Lobby full" : "Join lobby") {
                    guard let id = lobby.id else { return }
                    perform { try await service.joinLobby(id: id, playerName: playerName) }
                }
                .buttonStyle(.borderedProminent)
                .tint(accent).foregroundStyle(PT.onAccent).controlSize(.large)
                .disabled(joinedLobbyID != nil || lobby.members.count >= lobby.capacity)
            }
        }
        .disabled(busy || uid == nil)
    }

    private func lobbyControls(_ lobby: PartyLobby, ready: Bool) -> some View {
        let muted = mutedRoomID == lobby.id
        let tile = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return HStack(spacing: 10) {
            Button {
                mutedRoomID = muted ? nil : lobby.id
            } label: {
                Image(systemName: muted ? "mic.slash.fill" : "mic.fill")
                    .font(.title3)
                    .foregroundStyle(muted ? PT.danger : PT.text)
                    .frame(width: 54, height: 54)
                    .background(muted ? Color.pink.opacity(0.16) : card, in: tile)
                    .overlay { tile.strokeBorder(PT.text.opacity(0.10)) }
            }
            .accessibilityLabel(muted ? "Clear mute status" : "Set mute status")
            .accessibilityHint("Changes your local status only.")

            Button {
                guard let id = lobby.id else { return }
                perform { try await service.setReady(lobbyID: id, isReady: !ready) }
            } label: {
                readyLabel(ready)
            }
            .accessibilityLabel(ready ? "Cancel ready" : "Ready up")
            .accessibilityValue(ready ? "Ready" : "In lobby")
            .accessibilityHint(ready ? "Tap to cancel your ready status." : "Let your team know you’re ready.")

            Button(role: .destructive) {
                leaving = lobby
            } label: {
                Image(systemName: "phone.down.fill")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(Color(red: 0.83, green: 0.18, blue: 0.23),
                                in: tile)
            }
            .accessibilityLabel("Leave lobby")
        }
        .buttonStyle(.plain)
    }

    private let readyGreen = Color(red: 0.34, green: 1, blue: 0.60)

    private func readyLabel(_ ready: Bool) -> some View {
        let tile = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let ink = Color(red: 0.025, green: 0.12, blue: 0.08)
        return HStack(spacing: 7) {
            Image(systemName: ready ? "checkmark.circle.fill" : "bolt.fill")
                .font(.title3.bold())
            Text(ready ? "READY" : "READY UP")
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .tracking(0.8)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(ready ? readyGreen : ink)
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 54)
        .background {
            if ready {
                tile.fill(readyGreen.opacity(0.14))
            } else {
                LinearGradient(colors: [readyGreen, Color(red: 0.12, green: 0.88, blue: 0.53)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay(alignment: .trailing) {
                        HStack(spacing: 4) {
                            Rectangle().frame(width: 5)
                            Rectangle().frame(width: 10)
                        }
                        .foregroundStyle(ink.opacity(0.10))
                        .rotationEffect(.degrees(20))
                        .padding(.trailing, 5)
                        .accessibilityHidden(true)
                    }
                    .clipShape(tile)
            }
        }
        .overlay { tile.strokeBorder(ready ? readyGreen : PT.text.opacity(0.32), lineWidth: 1) }
        .shadow(color: ready ? .clear : readyGreen.opacity(0.18), radius: 9, y: 4)
        .contentShape(tile)
    }

    private var createLobbyForm: some View {
        NavigationStack {
            Form {
                TextField("Lobby name", text: $name)
                TextField("Game", text: $game)
                Picker("Region", selection: $region) {
                    Text("Choose a region").tag("")
                    ForEach(PlayRegion.all + ["Other"], id: \.self) { Text($0) }
                }
                if region == "Other" { TextField("Custom region", text: $customRegion) }
                Picker("Mode", selection: $newCategory) {
                    Text("Casual").tag("Casual")
                    Text("Competitive").tag("Competitive")
                }
                Stepper("Capacity: \(capacity)", value: $capacity, in: 2...12)
                if let validationIssue {
                    Label(validationIssue, systemImage: "info.circle").font(.footnote)
                }
                if busy { ProgressView("Creating lobby…") }
                if let error = lobbyError {
                    Text(error).foregroundStyle(.secondary)
                }
                Button("Create and join") {
                    perform {
                        let id = try await service.createLobby(
                            name: name, game: game, category: newCategory, region: selectedRegion,
                            capacity: capacity, playerName: playerName
                        )
                        selectedLobbyID = id
                        browserTab = .gaming
                        category = "All"
                        search = ""
                        showingLobbies = true
                        showingCreateLobby = false
                        name = ""
                        game = ""
                        region = ""
                        customRegion = ""
                    }
                }
                .disabled(busy || validationIssue != nil)
            }
            .disabled(busy)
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

    @State private var customRegion = ""
    private var selectedRegion: String { region == "Other" ? customRegion : region }
    private var validationIssue: String? {
        for (label, value) in [("lobby name", name), ("game", game), ("region", selectedRegion)] {
            if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Enter a \(label)." }
            if value.count > 60 { return "Keep the \(label) to 60 characters or fewer." }
        }
        return nil
    }

    private func tile(
        _ title: String, _ detail: String, icon: String,
        color: Color, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                Image(systemName: icon)
                    .foregroundStyle(color)
                    .frame(width: 36, height: 36)
                    .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                Text(title).font(.caption.bold()).lineLimit(2).minimumScaleFactor(0.85)
                Text(detail).font(.footnote).foregroundStyle(PT.text.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(card, in: RoundedRectangle(cornerRadius: 17))
            .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(PT.text.opacity(0.08)) }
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
                Text(detail).font(.footnote).foregroundStyle(PT.text.opacity(0.82))
            }
            Spacer(minLength: 4)
            Text(trailing).font(.caption2.bold()).foregroundStyle(color)
        }
        .padding(11)
        .background(card, in: RoundedRectangle(cornerRadius: 15))
        .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(PT.text.opacity(0.08)) }
    }

    private func gameTile(_ name: String, color: Color) -> some View {
        Button {
            activeDestination = .gameLibrary
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "gamecontroller.fill")
                    .font(.title)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 66)
                    .background(LinearGradient(colors: [color, color.opacity(0.30)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 14))
                Text(name).font(.caption.bold())
            }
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
    }
}

/// Party chat stays separate from direct messages and permanent Majlis rooms.
private struct PartyChat: View {
    let roomID: String
    let uid: String
    let senderName: String

    private struct Entry: Identifiable, Sendable {
        let id: String
        let authorID: String
        let author: String
        let text: String
    }
    @State private var entries: [Entry] = []
    @State private var listener: ListenerRegistration?
    @State private var session = UUID()
    @State private var draft = ""
    @State private var loading = true
    @State private var sending = false
    @State private var readError: String?
    @State private var sendError: String?

    private var messages: CollectionReference {
        Firestore.firestore().collection("lobbies").document(roomID).collection("messages")
    }
    private var trimmed: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSend: Bool {
        !loading && readError == nil && !sending && !trimmed.isEmpty && trimmed.count <= 500
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Party chat", systemImage: "bubble.left.and.bubble.right").font(.headline)
            if let readError {
                Text(readError).font(.footnote).foregroundStyle(PT.danger)
                Button("Retry chat") { listen() }.controlSize(.large).buttonStyle(.bordered)
            } else if loading {
                ProgressView("Connecting to chat…")
            } else if entries.isEmpty {
                Text("No messages yet. Say hello to your team.").font(.subheadline)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(entries) { entry in
                            VStack(alignment: .leading, spacing: 4) {
                                PublicPlayerProfileLink(playerID: entry.authorID, name: entry.author) {
                                    Text(entry.authorID == uid ? "You" : entry.author)
                                        .font(.footnote.bold()).foregroundStyle(PT.accent)
                                }
                                Text(entry.text).font(.body).textSelection(.enabled)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .defaultScrollAnchor(.bottom)
                .frame(height: 210)
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Message the party", text: $draft, axis: .vertical)
                    .lineLimit(1...4).textFieldStyle(.roundedBorder)
                    .disabled(sending)
                Button { send() } label: {
                    Group {
                        if sending { ProgressView() }
                        else { Image(systemName: "paperplane.fill") }
                    }
                    .frame(width: 44, height: 44)
                    .foregroundStyle(PT.onAccent).background(PT.accent, in: Circle())
                }
                .accessibilityLabel("Send message").disabled(!canSend)
            }
            if trimmed.count > 450 {
                Text("\(trimmed.count)/500 characters").font(.footnote)
                    .foregroundStyle(trimmed.count > 500 ? PT.danger : Color.primary)
            }
            if let sendError { Text(sendError).font(.footnote).foregroundStyle(PT.danger) }
        }
        .padding(16).background(PT.card, in: RoundedRectangle(cornerRadius: 16))
        .onAppear { listen() }
        .onDisappear {
            session = UUID()
            listener?.remove()
            listener = nil
            sending = false
        }
    }

    private func listen() {
        listener?.remove()
        session = UUID()
        let token = session
        loading = true
        sending = false
        readError = nil
        entries = []
        listener = messages.order(by: "createdAt", descending: true).limit(to: 50)
            .addSnapshotListener { snapshot, error in
                let rows = snapshot?.documents.reversed().compactMap { document -> Entry? in
                    let data = document.data()
                    guard let id = data["senderId"] as? String,
                          let name = data["senderName"] as? String,
                          let text = data["text"] as? String else { return nil }
                    return Entry(id: document.documentID, authorID: id, author: name, text: text)
                } ?? []
                Task { @MainActor in
                    guard session == token, Auth.auth().currentUser?.uid == uid else { return }
                    loading = false
                    readError = error?.localizedDescription
                    entries = rows
                }
            }
    }

    private func send() {
        guard canSend, Auth.auth().currentUser?.uid == uid else { return }
        let token = session
        let text = trimmed
        sending = true
        sendError = nil
        Task { @MainActor in
            defer { if session == token { sending = false } }
            do {
                try await messages.document().setData([
                    "senderId": uid, "senderName": senderName, "text": text,
                    "createdAt": FieldValue.serverTimestamp()
                ])
                if session == token { draft = "" }
            } catch {
                if session == token { sendError = error.localizedDescription }
            }
        }
    }
}
