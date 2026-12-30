import SwiftUI

/// Play Hub section: the player's own lobby if they are in one, otherwise open lobbies for them.
/// A Majlis room always shows below.
struct RecommendedLobbiesView: View {
    private struct Pick: Identifiable {
        let id: String
        let lobby: PartyLobby
        let reason: String
    }

    let lobbies: [PartyLobby]
    let joinedLobby: PartyLobby?
    let preferences: PlayerPreferences
    let onOpen: (PartyLobby) -> Void
    let onCreate: () -> Void
    let onEditPreferences: () -> Void
    let onOpenMajlis: (MajlisDestination) -> Void

    private var picks: [Pick] {
        let byID = Dictionary(lobbies.compactMap { lobby in lobby.id.map { ($0, lobby) } },
                              uniquingKeysWith: { first, _ in first })
        let candidates = byID.map { id, lobby in
            LobbyRecommender.Candidate(id: id, game: lobby.game, category: lobby.category, region: lobby.region,
                                       players: lobby.members.count, capacity: lobby.capacity)
        }
        return LobbyRecommender.picks(from: candidates, for: preferences).compactMap { pick in
            byID[pick.id].map { Pick(id: pick.id, lobby: $0, reason: pick.reason) }
        }
    }

    private var title: String {
        if joinedLobby != nil { return "Your lobby" }
        return preferences.hasPicks ? "Picked for you" : "Start here"
    }

    /// Middle East players see the Bahrain Majlis, everyone else sees the Gaming Majlis.
    private var majlis: MajlisDestination {
        preferences.region == "Middle East" ? .bahrain : .gaming
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                if preferences.hasPicks {
                    Button(action: onEditPreferences) {
                        Text("Edit games")
                            .font(.subheadline.bold())
                            .foregroundStyle(PT.highlight)
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                    }
                }
            }

            if let joinedLobby {
                Button { onOpen(joinedLobby) } label: {
                    RecommendationRow(title: joinedLobby.name, detail: joinedLobby.game,
                                      reason: "You're in this lobby", icon: "gamecontroller.fill",
                                      lobby: joinedLobby)
                }
            } else {
                if !preferences.hasPicks { choosePrompt }
                suggestions
            }

            Button { onOpenMajlis(majlis) } label: {
                RecommendationRow(title: majlis.chatTitle, detail: majlis.chatTopic,
                                  reason: "Drop in and chat", icon: "cup.and.saucer.fill",
                                  color: MajlisPalette.gold)
            }
        }
        .buttonStyle(.plain)
    }

    private var choosePrompt: some View {
        Button(action: onEditPreferences) {
            RecommendationRow(title: "What do you play?", detail: "Pick your games to see matching lobbies here.",
                              reason: "Choose games", icon: "gamecontroller.fill")
        }
    }

    @ViewBuilder private var suggestions: some View {
        let found = picks
        ForEach(found) { pick in
            Button { onOpen(pick.lobby) } label: {
                RecommendationRow(title: pick.lobby.name, detail: "\(pick.lobby.game) · \(pick.lobby.region)",
                                  reason: pick.reason, icon: "gamecontroller.fill",
                                  lobby: pick.lobby)
            }
            .accessibilityHint("Opens the lobby so you can join")
        }
        if found.isEmpty {
            Button(action: onCreate) {
                RecommendationRow(title: createTitle, detail: "No open lobbies right now.",
                                  reason: "Other players can join you", icon: "plus")
            }
        }
    }

    private var createTitle: String {
        preferences.games.first.map { "Create a lobby for \($0)" } ?? "Create a lobby"
    }
}
