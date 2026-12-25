import SwiftUI

struct GamertagSettingsView: View {
    var suggestion: String? = nil
    var onSaved: ((String) -> Void)? = nil
    var onSkip: (() -> Void)? = nil

    @State private var gamertag = ""
    @State private var loading = true
    @State private var saving = false
    @State private var error: String?
    @State private var saved = false

    var body: some View {
        Form {
            Section {
                TextField("Gamertag", text: Binding(get: { gamertag }, set: {
                    gamertag = $0
                    saved = false
                    error = nil
                }))
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if loading {
                    ProgressView("Loading gamertag")
                } else {
                    Button(saving ? "Saving…" : "Save gamertag") { Task { await save() } }
                        .disabled(saving || ProfileAndTournamentService.normalizedGamertag(gamertag) == nil)
                }
            } footer: {
                Text("Your gamertag appears on your shared player card. Use 3–24 letters, numbers, or underscores. You sign in with your email.")
            }
            if let error { Text(error).foregroundStyle(.pink) }
            if saved { Label("Gamertag saved", systemImage: "checkmark.circle").foregroundStyle(.green) }
            if let onSkip { Button("Skip for now", action: onSkip).disabled(saving) }
        }
        .navigationTitle("Gamertag")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task {
            if let suggestion { gamertag = suggestion }
            else {
                do { gamertag = try await ProfileAndTournamentService.shared.loadProfile().gamertag }
                catch { self.error = error.localizedDescription }
            }
            loading = false
        }
    }

    private func save() async {
        saving = true
        error = nil
        defer { saving = false }
        do {
            gamertag = try await ProfileAndTournamentService.shared.saveGamertag(gamertag)
            saved = true
            onSaved?(gamertag)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
