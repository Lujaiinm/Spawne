import SwiftUI
import FirebaseAuth
import FirebaseFirestore

struct PlayHubView: View {
    enum Destination {
        case gameLibrary, dailyDrop, rewards, bracket
    }

    @Binding var selectedTab: Int
    @State private var activeDestination: Destination?

    private let service = LobbyService()
    private enum BrowserTab: String, CaseIterable { case all = "All", gaming = "Gaming", majlis = "Majlis" }
    @State private var browserTab: BrowserTab = .all
    @State private var communityRooms: [MajlisRoom] = []
    @State private var communityListener: ListenerRegistration?
    @State private var communityError: String?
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

    private let background = Color(red: 0.035, green: 0.035, blue: 0.05)
    private let card = Color(red: 0.075, green: 0.075, blue: 0.10)
    private let accent = Color(red: 0.43, green: 0.66, blue: 1)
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
            hub.navigationDestination(item: $activeDestination) { destination in
                switch destination {
                case .gameLibrary:
                    DiscoverView()
                case .dailyDrop:
                    DailyDropView()
                case .rewards:
                    RewardsView()
                case .bracket:
                    TournamentView(selectedTab: $selectedTab)
                }
            }
        }
        .onChange(of: showingLobbies) { _, _ in watchMajlis() }
        .onAppear { startListening() }
        .onDisappear { stopListening() }
    }

    private var hub: some View {
        page {
            hero

            LazyVGrid(columns: columns, spacing: 10) {
                tile("Game library", "4 games connected", icon: "books.vertical", color: .purple) {
                    activeDestination = .gameLibrary
                }
                tile("Daily drop", "Streak: \(dropStore.streakCount) \(dropStore.streakCount == 1 ? "day" : "days")", icon: "bolt", color: accent) {
                    activeDestination = .dailyDrop
                }
                tile("Rewards", "\(dropStore.points.formatted()) SP", icon: "gift", color: .orange) {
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
            LazyVGrid(columns: columns, spacing: 10) {
                recent("Valorant", hours: "42h this month", color: .pink)
                recent("Overwatch 2", hours: "18h this month", color: .orange)
                recent("Fortnite", hours: "11h this month", color: .purple)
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

                    heading(selectedLobby.map { "\($0.game) · \($0.category)".uppercased() } ?? "PLAY HUB",
                            title: selectedLobby?.name ?? "Find a lobby")
                }

                if let error = lobbyError, browserTab != .majlis {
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

    private var hero: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Ready up?").font(.largeTitle.bold())
            Text("Find a squad or settle in for a chat.")
                .font(.subheadline).foregroundStyle(.white.opacity(0.84))
            Button {
                selectedLobbyID = nil
                category = "All"
                browserTab = .all
                search = ""
                showingLobbies = true
            } label: {
                HStack {
                    Text("Find a lobby")
                    Image(systemName: "arrow.right")
                }
                .font(.subheadline.bold()).frame(minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white)
            .foregroundStyle(background)
            .accessibilityHint("Browse all gaming and Majlis rooms")
        }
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
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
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
                Button { showingCreateLobby = true } label: {
                    Image(systemName: "plus").frame(width: 44, height: 44)
                        .background(accent.opacity(0.16), in: Circle())
                }
                .accessibilityLabel("Create lobby")
                .disabled(joinedLobbyID != nil || busy || loading || lobbyError != nil)
            }
            .font(.subheadline.bold()).tint(accent)

            if loading {
                ProgressView("Loading lobbies")
            } else if games.isEmpty && lobbyError == nil {
                Text("No matching gaming lobbies.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(games) { lobby in
                Button {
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
        watchMajlis()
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
                case .success(let latest):
                    rooms = latest
                    if let selectedLobbyID, !latest.contains(where: { $0.id == selectedLobbyID }) {
                        self.selectedLobbyID = nil
                    }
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
                         icon: member.isReady ? "checkmark.circle.fill" : "person.crop.circle",
                         trailing: "", color: member.isReady ? readyGreen : accent)
                }
            }

            ForEach(0..<max(0, lobby.capacity - lobby.members.count), id: \.self) { _ in
                line("Open slot", "Available to join", icon: "plus", trailing: "", color: .gray)
            }

            Text("\(lobby.category)  ·  \(lobby.region)")
                .font(.footnote).foregroundStyle(.secondary)
                .padding(.vertical, 6)

            if me != nil {
                lobbyControls(lobby, ready: ready)
            } else if let joinedLobbyID {
                Text("Leave your current lobby to join this one.").font(.footnote).foregroundStyle(.secondary)
                Button("Return to my lobby") { selectedLobbyID = joinedLobbyID }
                    .buttonStyle(.bordered).tint(accent)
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

    private func lobbyControls(_ lobby: PartyLobby, ready: Bool) -> some View {
        let muted = mutedRoomID == lobby.id
        let tile = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return HStack(spacing: 10) {
            Button {
                mutedRoomID = muted ? nil : lobby.id
            } label: {
                Image(systemName: muted ? "mic.slash.fill" : "mic.fill")
                    .font(.title3)
                    .foregroundStyle(muted ? Color.pink : Color.white)
                    .frame(width: 54, height: 54)
                    .background(muted ? Color.pink.opacity(0.16) : card, in: tile)
                    .overlay { tile.strokeBorder(.white.opacity(0.10)) }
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
                guard let id = lobby.id else { return }
                perform {
                    try await service.leaveLobby(id: id)
                    if selectedLobbyID == id { selectedLobbyID = nil }
                    mutedRoomID = nil
                }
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
        .overlay { tile.strokeBorder(ready ? readyGreen : Color.white.opacity(0.32), lineWidth: 1) }
        .shadow(color: ready ? .clear : readyGreen.opacity(0.18), radius: 9, y: 4)
        .contentShape(tile)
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
                        browserTab = .gaming
                        category = "All"
                        search = ""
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
                    .frame(width: 36, height: 36)
                    .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                Text(title).font(.caption.bold()).lineLimit(2).minimumScaleFactor(0.85)
                Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
            }
            .padding(10)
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
            Text(trailing).font(.caption2.bold()).foregroundStyle(color)
        }
        .padding(11)
        .background(card, in: RoundedRectangle(cornerRadius: 15))
        .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(.white.opacity(0.08)) }
    }

    private func recent(_ name: String, hours: String, color: Color) -> some View {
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
                Text(hours).font(.caption2).foregroundStyle(.secondary)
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
        .environment(\.colorScheme, .dark)
    }
}
