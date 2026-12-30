import SwiftUI

/// Lets a player pick the games they play. Used at sign-up and when editing preferences.
struct GamePicker: View {
    // One column at the largest text sizes, so names fit.
    @Environment(\.dynamicTypeSize) private var textSize
    @Binding var games: [String]
    /// Held by the parent, so a typed game still counts if the player moves on without tapping Add.
    @Binding var otherGame: String

    private var choices: [String] {
        PopularGames.games + games.filter { !PopularGames.games.contains($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: textSize.isAccessibilitySize ? 260 : 145), spacing: 10)], spacing: 10) {
                ForEach(choices, id: \.self) { game in
                    ChoiceButton(title: game, isSelected: games.contains(game)) { toggle(game) }
                }
            }

            HStack(spacing: 10) {
                TextField("Add another game", text: $otherGame)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit(addOther)
                Button(action: addOther) {
                    Text("Add").bold().frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                }
                    .disabled(otherGame.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 14)
            .ptCard(radius: 14)
        }
        .tint(PT.highlight)
    }

    private func toggle(_ game: String) {
        if games.contains(game) {
            games.removeAll { $0 == game }
        } else {
            games.append(game)
        }
    }

    private func addOther() {
        games = PopularGames.adding(otherGame, to: games)
        otherGame = ""
    }
}
