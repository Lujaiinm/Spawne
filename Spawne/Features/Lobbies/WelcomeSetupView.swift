import SwiftUI

/// Shown once to a new account: a name, the games they play, and how they like to play.
struct WelcomeSetupView: View {
    private enum Step: Int, CaseIterable {
        case name, games, style

        var title: String {
            switch self {
            case .name: "What should we call you?"
            case .games: "What do you play?"
            case .style: "How do you like to play?"
            }
        }

        var detail: String {
            switch self {
            case .name: "This is the name other players see. You can change it any time in your profile."
            case .games: "Pick as many as you like. We'll show you lobbies for these games."
            case .style: "We use this to put the right lobbies first."
            }
        }
    }

    let userID: String
    let onFinish: () -> Void

    @State private var step = Step.name
    @State private var name = ""
    @State private var gamertag = ""
    /// The gamertag from sign-up, once it has been filled in for the player.
    @State private var savedGamertag: String?
    /// Set by Continue on the name step, so going back and then skipping still keeps them.
    @State private var acceptedName = ""
    @State private var acceptedGamertag: String?
    /// The player saw their gamertag and cleared the field.
    @State private var removesGamertag = false
    @State private var preferences = PlayerPreferences()
    @State private var otherGame = ""
    @State private var shareCard = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    private let service = PlayerSetupService()
    private var cleanName: String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
    }
    private var cleanGamertag: String? { ProfileAndTournamentService.normalizedGamertag(gamertag) }
    private var hasTypedGamertag: Bool {
        !gamertag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var isLastStep: Bool { step == .style }

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(step.title).font(.largeTitle.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text(step.detail).foregroundStyle(PT.textSecondary)
                    }

                    switch step {
                    case .name: nameFields
                    case .games: GamePicker(games: $preferences.games, otherGame: $otherGame)
                    case .style: styleFields
                    }

                    if let errorMessage {
                        Text(errorMessage).font(.footnote).foregroundStyle(PT.danger)
                    }
                }
                .frame(maxWidth: 520)
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .disabled(isSaving)
        }
        .safeAreaInset(edge: .bottom) { footer }
        .foregroundStyle(PT.text)
        .background { PTBackground() }
        .task { await fillInGamertag() }
    }

    private var header: some View {
        VStack(spacing: 14) {
            HStack {
                if step != .name {
                    Button(action: goBack) {
                        Label("Back", systemImage: "chevron.left").frame(minHeight: 44).contentShape(.rect)
                    }
                    .disabled(isSaving)
                }
                Spacer()
                Button(action: skip) {
                    Text("Skip for now").frame(minHeight: 44).contentShape(.rect)
                }
            }
            .tint(PT.text)

            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.self) { item in
                    Capsule()
                        .fill(item.rawValue <= step.rawValue ? PT.highlight : PT.text.opacity(0.15))
                        .frame(height: 4)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
        }
        .frame(maxWidth: 520)
        .padding(.horizontal, 24)
        .padding(.top, 8)
    }

    private var nameFields: some View {
        VStack(spacing: 18) {
            PTField(label: "Display name", text: $name)
                .textContentType(.nickname)
            PTField(label: "Gamertag (optional)", text: $gamertag)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }

    private var styleFields: some View {
        VStack(alignment: .leading, spacing: 20) {
            PlayStylePicker(preferences: $preferences)

            Toggle(isOn: $shareCard) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Let other players find me").bold()
                    Text("They'll see your name, gamertag and status. You need this to add friends.")
                        .font(.footnote).foregroundStyle(PT.textSecondary)
                }
            }
            .tint(PT.accent)
            .padding(14)
            .ptCard(radius: 16)
        }
    }

    private var footer: some View {
        PTPrimaryButton(title: isSaving ? "Saving…" : (isLastStep ? "Start playing" : "Continue"),
                        action: goForward)
        .opacity(cleanName.isEmpty ? 0.45 : 1)
        .disabled(cleanName.isEmpty || isSaving)
        .frame(maxWidth: 520)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(PT.bg)
    }

    private func goBack() {
        errorMessage = nil
        step = Step(rawValue: step.rawValue - 1) ?? .name
    }

    /// The gamertag from sign-up, so nobody has to type it twice.
    private func fillInGamertag() async {
        guard let saved = try? await ProfileAndTournamentService.shared.loadProfile().gamertag,
              !saved.isEmpty, step == .name, !hasTypedGamertag else { return }
        savedGamertag = saved
        gamertag = saved
    }

    private func goForward() {
        errorMessage = nil
        if step == .name {
            if hasTypedGamertag, cleanGamertag == nil {
                errorMessage = "Use 3–24 letters, numbers, or underscores for your gamertag."
                return
            }
            acceptedName = cleanName
            acceptedGamertag = cleanGamertag
            removesGamertag = savedGamertag != nil && cleanGamertag == nil
        }
        preferences.games = PopularGames.adding(otherGame, to: preferences.games)
        otherGame = ""
        if let next = Step(rawValue: step.rawValue + 1) {
            step = next
        } else {
            Task { await finish() }
        }
    }

    private func skip() {
        preferences.games = PopularGames.adding(otherGame, to: preferences.games)
        service.skip(uid: userID, name: acceptedName, gamertag: acceptedGamertag,
                     removesGamertag: removesGamertag, preferences: preferences)
        onFinish()
    }

    private func finish() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await service.finish(
                uid: userID,
                name: acceptedName,
                gamertag: acceptedGamertag,
                removesGamertag: removesGamertag,
                preferences: preferences,
                shareCard: shareCard
            )
            onFinish()
        } catch {
            errorMessage = error.friendlyDescription(action: "save your choices")
        }
    }
}
