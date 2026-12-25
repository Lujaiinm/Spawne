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
                TextField("Username", text: Binding(get: { username }, set: {
                    username = $0
                    saved = false
                    error = nil
                }))
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if loading {
                    ProgressView("Loading username")
                } else {
                    Button(saving ? "Saving…" : "Save username") { Task { await save() } }
                        .disabled(saving || UsernameService.normalized(username) == nil)
                }
            } footer: {
                Text("Use 3–24 letters, numbers, or underscores. Your recovery email still works for signing in.")
            }
            if let error { Text(error).foregroundStyle(.pink) }
            if saved { Label("Username saved", systemImage: "checkmark.circle").foregroundStyle(.green) }
            if let onFinish { Button("Skip for now", action: onFinish).disabled(saving) }
        }
        .navigationTitle("Sign-in username")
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
