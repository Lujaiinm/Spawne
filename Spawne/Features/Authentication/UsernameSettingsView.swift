import SwiftUI

struct UsernameSettingsView: View {
    var suggestion: String? = nil
    var onFinish: (() -> Void)? = nil

    @State private var username = ""
    @State private var loading = true
    @State private var saving = false
    @State private var error: String?
    @State private var saved = false

    var body: some View {
        Form {
            Section {
                TextField("Gamertag", text: Binding(get: { username }, set: {
                    username = $0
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
                        .disabled(saving || UsernameService.normalized(username) == nil)
                }
            } footer: {
                Text("Your gamertag is your username. Save it to use it for sign-in and show it on your shared player card. Use 3–24 letters, numbers, or underscores.")
            }
            if let error { Text(error).foregroundStyle(.pink) }
            if saved { Label("Gamertag saved", systemImage: "checkmark.circle").foregroundStyle(.green) }
            if let onFinish { Button("Skip for now", action: onFinish).disabled(saving) }
        }
        .navigationTitle("Gamertag")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let suggestion { username = suggestion }
            else {
                do { username = try await UsernameService.currentUsername() }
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
            username = try await UsernameService.save(username)
            saved = true
            onFinish?()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
