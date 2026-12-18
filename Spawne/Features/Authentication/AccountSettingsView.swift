import SwiftUI

struct AccountSettingsView: View {
    @State private var isGuest = AuthService.shared.isGuest
    @State private var showLink = false
    @State private var confirmingSignOut = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                if isGuest {
                    LabeledContent("Signed in as", value: "Guest")
                    Button("Add email login") { showLink = true }
                } else {
                    if let email = AuthService.shared.currentEmail {
                        LabeledContent("Email", value: email)
                    }
                    NavigationLink("Reset password") {
                        LoginView(mode: .resetPassword, email: AuthService.shared.currentEmail ?? "", embedded: true)
                            .navigationBarTitleDisplayMode(.inline)
                    }
                }
            }

            Section {
                Button("Sign out", role: .destructive) {
                    confirmingSignOut = true
                }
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
                    do {
                        try AuthService.shared.signOut()
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            }
        } message: {
            if isGuest {
                Text("Add an email and password so you can sign back in to this profile. Then return here to sign out.")
            }
        }
    }
}
