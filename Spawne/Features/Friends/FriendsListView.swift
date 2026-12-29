// Sprint 3 — Feature 2: Friends. Existing callback API retained.
import SwiftUI
import FirebaseAuth
import FirebaseFirestore

enum SocialListFilter: String, CaseIterable {
    case friends = "Friends", requests = "Requests", discover = "Discover"
    case followers = "Followers", following = "Following"
}

struct FriendsListView: View {
    @Environment(\.dismiss) private var dismiss
    private let onJoin: ((String) -> Void)?
    private let onMessage: ((String) -> Void)?
    private let showsBackButton: Bool

    init(onJoin: ((String) -> Void)? = nil,
         onMessage: ((String) -> Void)? = nil,
         showsBackButton: Bool = false, initialFilter: SocialListFilter = .friends) {
        self.onJoin = onJoin
        self.onMessage = onMessage
        self.showsBackButton = showsBackButton
        _filter = State(initialValue: initialFilter)
    }

    @Environment(\.dynamicTypeSize) private var actionSize
    private typealias Player = FriendPlayer
    @StateObject private var social = FriendsService()
    @State private var profilePlayer: Player?
    @State private var chatFriend: Player?
    @State private var lobbyFriend: Player?
    @State private var removal: Removal?
    @State private var removingID: String?

    private enum Removal: String {
        case friend = "Remove friend"
        case follower = "Remove follower"
        case unfollow = "Unfollow"
    }
    @State private var removalPlayer: Player?
    @State private var search = ""
    @State private var filter: SocialListFilter = .friends
    @StateObject private var follow = FollowService()
    @State private var feedback: String?
    @State private var sharingCard = false
    @State private var confirmSharing = false
    @State private var shareNotice: String?

    private var friends: [Player] { social.players.filter { social.connections[$0.id] == .friend } }
    private var requests: [Player] { social.players.filter { social.connections[$0.id] == .incoming } }
    private var discoveries: [Player] {
        social.players.filter { social.connections[$0.id] == nil || social.connections[$0.id] == .outgoing }
    }
    // Follows the equipped reward theme (Sprint 4 global theme fix).
    private var background: Color { PT.bg }
    private var card: Color { PT.card }
    private var accent: Color { PT.accent }
    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isFollowTab: Bool { filter == .followers || filter == .following }
    private func followPlayers(_ ids: Set<String>) -> [Player] {
        let byID = Dictionary(uniqueKeysWithValues: social.players.map { ($0.id, $0) })
        return ids.sorted().map { id in
            byID[id] ?? FriendPlayer(id: id, name: "Unavailable player", handle: "", activity: "Card no longer visible", isPlaying: false)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    private var results: [Player] {
        let players: [Player]
        switch filter {
        case .friends: players = friends
        case .requests: players = requests
        case .discover: players = discoveries
        case .followers: players = followPlayers(follow.followers)
        case .following: players = followPlayers(follow.following)
        }
        return players.filter { query.isEmpty || "\($0.name) \($0.handle)".localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    if showsBackButton {
                        Button { dismiss() } label: {
                            Image(systemName: "arrow.left").frame(width: 44, height: 44)
                                .background(card, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Back to profile")
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("FRIENDS & ACTIVITY").font(.caption2.bold()).tracking(1.5).foregroundStyle(.secondary)
                        Text("Your circle").font(.title2.bold())
                    }
                }

                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search players or gamertags", text: $search)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    if !search.isEmpty {
                        Button { search = "" } label: { Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44) }
                            .buttonStyle(.plain).accessibilityLabel("Clear search")
                    }
                }
                .padding(13).background(card, in: RoundedRectangle(cornerRadius: 14))

                // Two rows avoid truncating five tabs on a narrow iPhone.
                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        filterButton(.friends, count: social.isReady ? friends.count : nil)
                        filterButton(.requests, count: social.isReady ? requests.count : nil)
                        filterButton(.discover)
                    }
                    HStack(spacing: 6) {
                        filterButton(.followers, count: follow.isReady ? follow.followers.count : nil)
                        filterButton(.following, count: follow.isReady ? follow.following.count : nil)
                    }
                }

                if let error = social.loadError {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Could not load your circle", systemImage: "exclamationmark.circle")
                            .font(.headline)
                        Text(error).font(.footnote).foregroundStyle(.secondary)
                        Button("Retry") { social.retry() }.buttonStyle(.bordered).tint(accent)
                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(card, in: RoundedRectangle(cornerRadius: 16))
                } else if !social.isReady {
                    ProgressView("Loading your circle…").frame(maxWidth: .infinity).padding(24)
                } else if isFollowTab && !follow.isReady {
                    if let error = follow.loadError {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Could not load follows").font(.headline)
                            Text(error).font(.footnote).foregroundStyle(.secondary)
                            Button("Retry") { follow.retry() }.buttonStyle(.bordered)
                        }.padding(14)
                    } else { ProgressView("Loading follows…").padding(24) }
                } else {
                    if !isFollowTab, let error = follow.loadError {
                        HStack {
                            Text("Follow unavailable: \(error)").font(.caption).foregroundStyle(.secondary)
                            Button("Retry") { follow.retry() }.buttonStyle(.bordered)
                        }
                    }
                    if filter == .discover { shareCardPanel }
                    if results.isEmpty {
                        emptyState
                    } else if filter == .friends {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            let playing = results.filter {
                                social.presenceByID[$0.id]?.displayStatus(at: context.date) == .inGame
                            }
                            let playingIDs = Set(playing.map(\.id))
                            VStack(alignment: .leading, spacing: 8) {
                                section("Playing", players: playing)
                                section("Other friends", players: results.filter { !playingIDs.contains($0.id) })
                            }
                        }
                    } else {
                        ForEach(results) { player in playerRow(player) }
                    }
                }
            }
            .padding(16).frame(maxWidth: 580).frame(maxWidth: .infinity)
        }
        .onAppear { social.start(); follow.start() }
        .onDisappear { social.stop(); follow.stop(); shareNotice = nil }
        .sheet(item: $profilePlayer) { player in
            PublicPlayerProfileView(playerID: player.id)
        }
        .fullScreenCover(item: $chatFriend) { friend in
            FriendConversation(friend: friend)
        }
        .sheet(item: $lobbyFriend) { friend in
            PlayHubView(friend: friend)
        }
        .confirmationDialog(removal?.rawValue ?? "Confirm change", isPresented: Binding(
            get: { removal != nil }, set: { if !$0 { removal = nil } }
        ), titleVisibility: .visible, presenting: removalPlayer) { player in
            if let action = removal {
                Button(action.rawValue, role: .destructive) {
                    Task { await confirm(action, player: player) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { player in
            Text("This changes your connection with \(player.name). Other connections will stay the same.")
        }
        .onChange(of: follow.actionError) { _, message in
            if let message { feedback = message; follow.actionError = nil }
        }
        .onChange(of: social.errorMessage) { _, message in
            if let message { feedback = message; social.errorMessage = nil }
        }
        .background(background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog(social.hasSharedCard ? "Refresh your public player card?" : "Share your public player card?",
                            isPresented: $confirmSharing, titleVisibility: .visible) {
            Button(social.hasSharedCard ? "Refresh card" : "Share card") { publishCard() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Signed-in Spawne players can find your name, gamertag and activity shown on your card. Your private profile document is not shared.")
        }
        .alert("Social", isPresented: Binding(get: { feedback != nil }, set: { if !$0 { feedback = nil } })) {
            Button("OK", role: .cancel) { feedback = nil }
        } message: { Text(feedback ?? "") }
    }

    private func ask(_ action: Removal, about player: Player) {
        removalPlayer = player
        removal = action
    }

    private func confirm(_ action: Removal, player: Player) async {
        guard removingID == nil else { return }
        removingID = player.id
        defer { removingID = nil }
        switch action {
        case .friend:
            await social.change(.remove, for: player)
        case .unfollow:
            await follow.setFollowing(false, playerID: player.id)
        case .follower:
            guard follow.isReady, follow.followers.contains(player.id),
                  let uid = Auth.auth().currentUser?.uid, uid != player.id else { return }
            let db = Firestore.firestore()
            let users = db.collection("users")
            let batch = db.batch()
            batch.deleteDocument(users.document(uid).collection("followers").document(player.id))
            batch.deleteDocument(users.document(player.id).collection("following").document(uid))
            do { try await batch.commit() }
            catch { if Auth.auth().currentUser?.uid == uid { feedback = error.localizedDescription } }
        }
    }

    private func filterButton(_ item: SocialListFilter, count: Int? = nil) -> some View {
        Button { filter = item } label: {
            Text(item.rawValue + (count.map { " \($0)" } ?? ""))
                .font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(filter == item ? accent.opacity(0.25) : card, in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(filter == item ? accent : PT.text)
        }.buttonStyle(.plain)
        .accessibilityAddTraits(filter == item ? .isSelected : [])
    }

    private var shareCardPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(social.hasSharedCard ? "Your player card is shared" : "Make your player card discoverable",
                  systemImage: social.hasSharedCard ? "checkmark.seal" : "person.crop.rectangle")
                .font(.subheadline.bold())
            Text(social.hasSharedCard ? "Refresh your player card after changing your name, gamertag or activity."
                 : "Share your name, gamertag and activity so other signed-in players can find you. Sharing is required before you send requests or follow players.")
                .font(.footnote).foregroundStyle(.secondary)
            if sharingCard { ProgressView("Saving card…") }
            else {
                Button(social.hasSharedCard ? "Refresh player card" : "Share my player card") { confirmSharing = true }
                    .buttonStyle(.borderedProminent).tint(accent).foregroundStyle(.white).controlSize(.large)
            }
            if let shareNotice { Text(shareNotice).font(.caption).foregroundStyle(.green) }
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(card, in: RoundedRectangle(cornerRadius: 16))
    }

    private func publishCard() {
        guard !sharingCard, social.isReady else { return }
        sharingCard = true
        shareNotice = nil
        Task {
            defer { sharingCard = false }
            do {
                try await social.sharePlayerCard()
                shareNotice = "Your public player card was saved."
            } catch is CancellationError { }
            catch { feedback = error.localizedDescription }
        }
    }

    private var emptyState: some View {
        let title: String
        let detail: String
        let icon: String
        if !query.isEmpty {
            title = "No matching players"; detail = "Try a different name or gamertag."; icon = "magnifyingglass"
        } else {
            switch filter {
            case .friends:
                title = "Your circle is empty"; detail = "Find players in Discover and send your first friend request."; icon = "person.2"
            case .requests:
                title = "No pending requests"; detail = "New incoming requests will appear here."; icon = "tray"
            case .discover:
                title = "No new players to show"; detail = "Players appear here when they share their player cards."; icon = "person.crop.circle.badge.plus"
            case .followers:
                title = "No followers yet"; detail = "Players who follow your public card appear here."; icon = "person.2"
            case .following:
                title = "Not following anyone yet"; detail = "Find a player in Discover and tap Follow."; icon = "person.badge.plus"
            }
        }
        return VStack(spacing: 10) {
            Image(systemName: icon).font(.title2).foregroundStyle(accent)
            Text(title).font(.headline)
            Text(detail).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if !query.isEmpty {
                Button("Clear search") { search = "" }.buttonStyle(.bordered).tint(accent)
            } else if filter == .friends || filter == .following {
                Button("Discover players") { filter = .discover }.buttonStyle(.borderedProminent).tint(accent)
            }
        }.padding(24).frame(maxWidth: .infinity).background(card, in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder private func section(_ title: String, players: [Player]) -> some View {
        if !players.isEmpty {
            LazyVStack(alignment: .leading, spacing: 8) {
                Text(title).font(.headline).padding(.bottom, 4)
                ForEach(players) { player in playerRow(player) }
            }.padding(.top, 8)
        }
    }

    private func playerRow(_ player: Player) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Circle().fill(accent.opacity(0.15))
                    .overlay { Text(String(player.name.prefix(1))).font(.subheadline.bold()) }
                    .frame(width: 42, height: 42).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Button {
                        profilePlayer = player
                    } label: {
                        HStack(spacing: 5) {
                            Text(player.name).font(.subheadline.bold())
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(PT.textSecondary)
                        }
                        .foregroundStyle(PT.text)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open \(player.name)’s profile")
                    Text(player.handle.isEmpty || player.handle.hasPrefix("@") ? player.handle : "@" + player.handle)
                        .font(.footnote).foregroundStyle(PT.text.opacity(0.82))
                    if !player.handle.isEmpty {
                        PresenceStatusText(presence: social.presenceByID[player.id])
                    }
                    if follow.isReady, let status = followStatus(for: player) {
                        Text(status)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
                let isFriend = canManageFriendship(with: player) && social.connections[player.id] == .friend
                let isFollower = follow.isReady && follow.followers.contains(player.id)
                if removingID == player.id || social.pendingPlayerIDs.contains(player.id) || follow.pending.contains(player.id) {
                    ProgressView().frame(width: 44, height: 44)
                } else if isFriend || isFollower {
                    Menu {
                        if isFriend {
                            if let onMessage {
                                Button("Message in Inbox") { onMessage(player.handle) }
                            }
                            if let onJoin {
                                Button("Open Play hub") { onJoin(player.handle) }
                            }
                            Button("Remove friend", role: .destructive) { ask(.friend, about: player) }
                        }
                        if isFollower {
                            Button("Remove follower", role: .destructive) { ask(.follower, about: player) }
                        }
                    } label: {
                        Image(systemName: "ellipsis").foregroundStyle(PT.text).frame(width: 44, height: 44)
                            .background(PT.text.opacity(0.07), in: Circle())
                    }.accessibilityLabel("Manage \(player.name)")
                    .disabled(removingID != nil)
                }
            }
            if actionSize.isAccessibilitySize {
                VStack(spacing: 8) {
                    actions(for: player)
                    followButton(player)
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 9) {
                    actions(for: player)
                    followButton(player)
                }
                .buttonStyle(.plain)
            }
        }
        .disabled(removingID == player.id)
        .padding(12).background(card, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(PT.text.opacity(0.08)) }
    }

    private func followStatus(for player: Player) -> String? {
        switch (follow.following.contains(player.id), follow.followers.contains(player.id)) {
        case (true, true): return "Mutual follow"
        case (true, false): return "Following"
        case (false, true): return "Follows you"
        case (false, false): return nil
        }
    }

    private func followButton(_ player: Player) -> some View {
        let alreadyFollowing = follow.following.contains(player.id)
        let visible = social.players.contains { $0.id == player.id }
        let title = alreadyFollowing ? "Following" : (follow.followers.contains(player.id) ? "Follow back" : "Follow")
        return Button {
            if alreadyFollowing { ask(.unfollow, about: player) }
            else { Task { await follow.setFollowing(true, playerID: player.id) } }
        } label: {
            rowAction(title, icon: alreadyFollowing ? "checkmark" : "heart", primary: false)
        }
        .accessibilityLabel(alreadyFollowing ? "Unfollow \(player.name)" : "\(title) \(player.name)")
        .disabled(!follow.isReady || follow.pending.contains(player.id) || (!alreadyFollowing && (!social.hasSharedCard || !visible)))
        .accessibilityHint(!follow.isReady ? "Follow data unavailable" : (!social.hasSharedCard && !alreadyFollowing ? "Share your card in Discover first" : ""))
    }

    private func canManageFriendship(with player: Player) -> Bool {
        social.isReady && social.players.contains { $0.id == player.id }
    }

    @ViewBuilder private func actions(for player: Player) -> some View {
        if canManageFriendship(with: player) {
            friendAction(player)
                .disabled(social.pendingPlayerIDs.contains(player.id))
        }
    }

    @ViewBuilder private func friendAction(_ player: Player) -> some View {
        switch social.connections[player.id] {
        case .friend:
            Button { chatFriend = player } label: {
                rowAction("Message", icon: "bubble.left")
            }
            .accessibilityLabel("Message \(player.name)")
            Button { lobbyFriend = player } label: {
                if actionSize.isAccessibilitySize {
                    rowAction("Find lobby", icon: "gamecontroller", primary: false)
                } else {
                    Image(systemName: "gamecontroller")
                        .font(.headline)
                        .foregroundStyle(accent)
                        .frame(width: 44, height: 44)
                        .background(accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
                        .contentShape(Rectangle())
                }
            }
            .accessibilityLabel("Find \(player.name)’s lobby")
        case .incoming:
            Button {
                Task { await social.change(.accept, for: player) }
            } label: {
                rowAction("Accept", icon: "person.crop.circle.badge.checkmark")
            }
            .accessibilityLabel("Accept request from \(player.name)")
        case .outgoing:
            rowAction("Request sent", icon: "clock", primary: false)
                .accessibilityLabel("Request sent")
        case nil:
            Button {
                Task { await social.change(.send, for: player) }
            } label: {
                rowAction("Add friend", icon: "person.badge.plus")
            }
            .disabled(!social.hasSharedCard)
            .accessibilityHint(social.hasSharedCard ? "" : "Share your card in Discover first")
        }
    }

    private func rowAction(_ title: String, icon: String, primary: Bool = true) -> some View {
        Label(title, systemImage: icon)
            .font(.footnote.weight(.semibold))
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(primary ? .white : accent)
            .background(primary ? accent : accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
    }
}

private struct FriendConversation: View {
    let friend: FriendPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var conversation: ChatThread?
    @State private var userID: String?
    @State private var failure: String?
    @State private var attempt = 0

    var body: some View {
        if let conversation, let userID {
            ChatRoomView(chat: conversation, userId: userID)
        } else {
            VStack(spacing: 16) {
                if let failure {
                    Text("Couldn’t open chat with \(friend.name)").font(.headline)
                    Text(failure).foregroundStyle(.secondary)
                    Button("Try again") { attempt += 1 }
                } else {
                    ProgressView("Opening chat with \(friend.name)…")
                }
                Button("Back to friends") { dismiss() }
            }
            .multilineTextAlignment(.center)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.ignoresSafeArea())
            .task(id: attempt) { await openChat() }
        }
    }

    @MainActor
    private func openChat() async {
        failure = nil
        do {
            guard let uid = AuthService.shared.currentUserId else {
                failure = "Sign in to message your friends."
                return
            }
            try Task.checkCancellation()
            let member = ChatMember(id: friend.id, name: friend.name, handle: friend.handle)
            let thread = try await ChatService.shared.startChat(userId: uid, players: [member], groupName: nil)
            try Task.checkCancellation()
            guard AuthService.shared.currentUserId == uid else {
                dismiss()
                return
            }
            userID = uid
            conversation = thread
        } catch {
            if !Task.isCancelled { failure = error.localizedDescription }
        }
    }
}
