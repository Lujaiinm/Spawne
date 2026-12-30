import SwiftUI

struct AccountSettingsView: View {
    var onGamertagSaved: ((String) -> Void)? = nil
    @State private var isGuest = AuthService.shared.isGuest
    @State private var showLink = false
    @State private var confirmingSignOut = false
    @State private var signingOut = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section("Appearance") {
                HStack(spacing: 12) {
                    ForEach(AppAppearance.allCases) { appearance in
                        appearanceButton(appearance)
                    }
                }
            }

            Section {
                if isGuest {
                    LabeledContent("Signed in as", value: "Guest")
                    Button("Add email login") { showLink = true }
                } else {
                    if let email = AuthService.shared.currentEmail {
                        LabeledContent("Email", value: email)
                    }
                    if AuthService.shared.currentEmail != nil {
                        NavigationLink("Change email") { ChangeEmailView() }
                    }
                    NavigationLink("Reset password") {
                        LoginView(mode: .resetPassword, email: AuthService.shared.currentEmail ?? "", embedded: true)
                            .navigationBarTitleDisplayMode(.inline)
                    }
                }
            }

            Section {
                NavigationLink("Gamertag") { GamertagSettingsView(onSaved: onGamertagSaved) }
                NavigationLink("Game preferences") {
                    EditPreferencesView(preferences: PlayerSync.shared.preferences)
                }
                .disabled(!PlayerSync.shared.isLoaded)
            }

            Section {
                Button("Sign out", role: .destructive) {
                    confirmingSignOut = true
                }
                .disabled(signingOut)
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.pink)
                }
            }
        }
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .navigationDestination(isPresented: $showLink) {
            LoginView(mode: .linkGuest, embedded: true)
                .navigationBarTitleDisplayMode(.inline)
                .onDisappear { isGuest = AuthService.shared.isGuest }
        }
        .alert(isGuest ? "Set up sign-in first" : "Sign out of Spawne?", isPresented: $confirmingSignOut) {
            Button("Cancel", role: .cancel) {}
            if isGuest {
                Button("Add email login") { showLink = true }
            } else {
                Button("Sign out", role: .destructive) {
                    guard !signingOut else { return }
                    signingOut = true
                    Task {
                        await ActivityPresenceController.shared.prepareForSignOut()
                        do {
                            try AuthService.shared.signOut()
                        } catch {
                            errorMessage = error.localizedDescription
                            ActivityPresenceController.shared.enterForeground()
                        }
                        signingOut = false
                    }
                }
            }
        } message: {
            if isGuest {
                Text("Add an email and password so you can sign back in to this profile. Then return here to sign out.")
            }
        }
    }

    private func appearanceButton(_ appearance: AppAppearance) -> some View {
        let selected = ThemeManager.shared.appearance == appearance
        return Button {
            ThemeManager.shared.setAppearance(appearance)
        } label: {
            Label(appearance.title, systemImage: appearance.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(selected ? Color.white : PT.text)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? PT.accent : PT.field, in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}


private struct ChangeEmailView: View {
    @State private var email = ""
    @State private var password = ""
    @State private var isSending = false
    @State private var sent = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                TextField("New email address", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Current password", text: $password)
                    .textContentType(.password)
                Button(isSending ? "Sending…" : "Send verification link") {
                    Task { await send() }
                }
                .disabled(isSending || sent || !email.contains("@") || password.isEmpty)
            } footer: {
                Text("Open the link sent to your new address to complete the change.")
            }
            if sent { Label("Verification link sent", systemImage: "checkmark.circle").foregroundStyle(.green) }
            if let errorMessage { Text(errorMessage).foregroundStyle(.pink) }
        }
        .disabled(isSending)
        .navigationTitle("Change email")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func send() async {
        isSending = true
        errorMessage = nil
        defer { isSending = false }
        do {
            try await AuthService.shared.requestEmailChange(
                to: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password
            )
            password = ""
            sent = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
