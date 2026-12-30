import SwiftUI

/// Change the games, mode and region picked at sign-up. Every change saves by itself.
struct EditPreferencesView: View {
    @State private var preferences: PlayerPreferences
    @State private var otherGame = ""
    @State private var errorMessage: String?

    init(preferences: PlayerPreferences) {
        _preferences = State(initialValue: preferences)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("We use these to pick lobbies for you on Play. Changes save automatically.")
                    .foregroundStyle(PT.textSecondary)
                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(PT.danger)
                }
                Text("Games").font(.headline)
                GamePicker(games: $preferences.games, otherGame: $otherGame)
                PlayStylePicker(preferences: $preferences)
            }
            .frame(maxWidth: 520)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(PT.text)
        .background { PTBackground() }
        .navigationTitle("Game preferences")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.visible, for: .navigationBar)
        .onChange(of: preferences) { _, latest in
            Task { await save(latest) }
        }
        .onDisappear {
            var latest = preferences
            latest.games = PopularGames.adding(otherGame, to: latest.games)
            guard latest != preferences else { return }
            Task { await save(latest) }
        }
    }

    private func save(_ latest: PlayerPreferences) async {
        guard let uid = AuthService.shared.currentUserId else { return }
        do {
            try await PlayerSetupService().save(latest, uid: uid)
            errorMessage = nil
        } catch {
            errorMessage = error.friendlyDescription(action: "save your preferences")
        }
    }
}
