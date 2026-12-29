import SwiftUI

struct PublicPlayerProfileView: View {
    let player: FriendPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var hasPublicWishlist = false
    @State private var checkingWishlist = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        PTAvatar(size: 64)
                        Text(player.name).font(.title.bold())
                        if !player.handle.isEmpty {
                            Text(player.handle).foregroundStyle(PT.textSecondary)
                        }
                        SharedActivityLabel(userID: player.id)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                    .ptCard()

                    if checkingWishlist {
                        ProgressView("Checking wishlist")
                    } else if hasPublicWishlist {
                        NavigationLink {
                            PublicWishlistView(player: player)
                        } label: {
                            HStack {
                                Label("Wishlist", systemImage: "heart")
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(PT.textSecondary)
                            }
                            .padding(16)
                            .ptCard()
                        }
                        .buttonStyle(.plain)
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
            .task(id: player.id) {
                hasPublicWishlist = (try? await GameLibraryService.shared
                    .publicWishlist(for: player.id, previewOnly: true)) != nil
                checkingWishlist = false
            }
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
                    Text("This wishlist isn’t public.").foregroundStyle(PT.textSecondary)
                } else if loadFailed {
                    Button("Retry loading wishlist") { Task { await load() } }
                        .buttonStyle(.bordered)
                } else if games.isEmpty {
                    Text("This wishlist is empty.").foregroundStyle(PT.textSecondary)
                } else {
                    ForEach(games) { game in
                        HStack(spacing: 12) {
                            PTIconTile(systemName: "gamecontroller", tint: PT.accent)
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
