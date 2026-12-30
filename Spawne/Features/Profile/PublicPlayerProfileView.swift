import FirebaseFirestore
import SwiftUI

struct PublicPlayerProfileLink<Label: View>: View {
    let playerID: String?
    let name: String
    @ViewBuilder let label: () -> Label
    @State private var showingProfile = false

    var body: some View {
        if let playerID, !playerID.isEmpty, playerID != AuthService.shared.currentUserId {
            Button { showingProfile = true } label: { label() }
                .buttonStyle(.plain)
                .accessibilityLabel("View \(name)’s profile")
                .sheet(isPresented: $showingProfile) {
                    PublicPlayerProfileView(playerID: playerID)
                }
        } else {
            label()
        }
    }
}

struct PublicPlayerProfileView: View {
    let playerID: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var player: FriendPlayer?
    @State private var avatarURL: String?
    @State private var bannerURL: String?
    @State private var wishlistPreview: DiscoverView.Game?
    @State private var checkingProfile = true
    @State private var loadError = false
    @State private var wishlistError = false
    @State private var loadID = UUID()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let player {
                        VStack(alignment: .leading, spacing: 6) {
                            if let bannerURL {
                                ProfilePhoto(url: bannerURL) { PT.card }
                                    .frame(height: 112)
                                    .clipShape(.rect(cornerRadius: 14))
                                    .accessibilityHidden(true)
                            }
                            ProfilePhoto(url: avatarURL) { PTAvatar(size: 64) }
                                .frame(width: 64, height: 64)
                                .clipShape(Circle())
                                .accessibilityHidden(true)
                            Text(player.name).font(.title.bold())
                            if !player.handle.isEmpty {
                                Text(player.handle).foregroundStyle(PT.textSecondary)
                            }
                            SharedActivityLabel(userID: player.id)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                        .ptCard()

                        PublicPetSection(playerID: player.id)

                        if let wishlistPreview {
                            NavigationLink {
                                PublicWishlistView(player: player)
                            } label: {
                                HStack(spacing: 12) {
                                    WishlistCover(game: wishlistPreview)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Wishlist").font(.headline)
                                        Text(wishlistPreview.name)
                                            .font(.subheadline)
                                            .foregroundStyle(PT.textSecondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").foregroundStyle(PT.textSecondary)
                                }
                                .padding(16)
                                .ptCard()
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Opens the shared wishlist")
                        } else if wishlistError {
                            Button("Retry wishlist") { Task { await loadProfile() } }
                        }
                    } else if checkingProfile {
                        ProgressView("Loading profile")
                    } else if loadError {
                        Button("Retry loading profile") { Task { await loadProfile() } }
                    } else {
                        ContentUnavailableView("Profile unavailable", systemImage: "person.crop.circle",
                            description: Text("This player hasn’t shared a player card."))
                    }
                }
                .padding(20)
            }
            .foregroundStyle(PT.text)
            .background { PTBackground() }
            .navigationTitle("Player profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task(id: scenePhase) {
                if scenePhase == .active { await loadProfile() }
            }
            .refreshable { await loadProfile() }
        }
    }

    private func loadProfile() async {
        let id = UUID()
        loadID = id
        wishlistPreview = nil
        avatarURL = nil
        bannerURL = nil
        loadError = false
        wishlistError = false
        checkingProfile = true
        defer { if loadID == id, !Task.isCancelled { checkingProfile = false } }
        do {
            let viewerID = try await AuthService.shared.signInIfNeeded()
            let snapshot = try await Firestore.firestore()
                .collection("spawnePlayersPublic").document(playerID).getDocument(source: .server)
            guard loadID == id, !Task.isCancelled, AuthService.shared.currentUserId == viewerID else { return }
            guard let data = snapshot.data(), !PlayerIdentity.isRetiredDemoCard(data) else {
                player = nil
                return
            }
            player = FriendPlayer(id: playerID, name: data["name"] as? String ?? "Player",
                                  handle: data["handle"] as? String ?? "",
                                  activity: data["activity"] as? String ?? "",
                                  isPlaying: data["isPlaying"] as? Bool ?? false)
            async let photoSnapshot = try? Firestore.firestore()
                .collection("playerProfilePhotos").document(playerID).getDocument(source: .server)
            do {
                let preview = try await GameLibraryService.shared.publicWishlist(for: playerID, previewOnly: true)
                guard loadID == id, !Task.isCancelled, AuthService.shared.currentUserId == viewerID else { return }
                wishlistPreview = preview?.first
            } catch {
                if loadID == id, !Task.isCancelled { wishlistError = true }
            }
            let photos = await photoSnapshot?.data()
            guard loadID == id, !Task.isCancelled, AuthService.shared.currentUserId == viewerID else { return }
            avatarURL = CloudinaryService.imageURL(photos?["avatarURL"] as? String)?.absoluteString
            bannerURL = CloudinaryService.imageURL(photos?["bannerURL"] as? String)?.absoluteString
        } catch {
            guard loadID == id, !Task.isCancelled else { return }
            player = nil
            loadError = true
        }
    }
}

private struct PublicWishlistView: View {
    let player: FriendPlayer
    @Environment(\.scenePhase) private var scenePhase
    @State private var loadID = UUID()
    @State private var games: [DiscoverView.Game] = []
    @State private var loading = true
    @State private var unavailable = false
    @State private var loadFailed = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if loading {
                    ProgressView("Loading wishlist")
                } else if unavailable {
                    Text("This wishlist is unavailable.").foregroundStyle(PT.textSecondary)
                } else if loadFailed {
                    Button("Retry loading wishlist") { Task { await load() } }
                        .buttonStyle(.bordered)
                } else if games.isEmpty {
                    Text("This wishlist is empty.").foregroundStyle(PT.textSecondary)
                } else {
                    ForEach(games) { game in
                        HStack(spacing: 12) {
                            WishlistCover(game: game)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(game.name).font(.headline)
                                if !game.genre.isEmpty {
                                    Text(game.genre).font(.caption).foregroundStyle(PT.textSecondary)
                                }
                            }
                            Spacer()
                        }
                        .padding(12)
                        .ptCard(radius: 16)
                    }
                }
            }
            .padding(20)
        }
        .foregroundStyle(PT.text)
        .background { PTBackground() }
        .navigationTitle("Wishlist")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: scenePhase) {
            if scenePhase == .active { await load() }
        }
        .refreshable { await load() }
    }

    private func load() async {
        let id = UUID()
        loadID = id
        games = []
        unavailable = false
        loadFailed = false
        loading = true
        defer { if loadID == id { loading = false } }
        do {
            let result = try await GameLibraryService.shared.publicWishlist(for: player.id)
            guard loadID == id, !Task.isCancelled else { return }
            games = result ?? []
            unavailable = result == nil
        } catch is CancellationError {
            return
        } catch {
            if loadID == id, !Task.isCancelled { loadFailed = true }
        }
    }
}

private struct WishlistCover: View {
    let game: DiscoverView.Game

    private var imageURL: String? {
        guard let url = URL(string: game.imageURL), url.scheme == "https", url.host == "media.rawg.io" else {
            return nil
        }
        return url.absoluteString
    }

    var body: some View {
        ProfilePhoto(url: imageURL) {
            PTIconTile(systemName: "gamecontroller", tint: PT.accent, size: 48)
        }
        .frame(width: 48, height: 48)
        .clipShape(.rect(cornerRadius: 10))
        .accessibilityHidden(true)
    }
}
