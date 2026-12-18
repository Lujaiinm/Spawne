import SwiftUI

struct AccountSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showingLogin = false
    @State private var confirmingSignOut = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                if AuthService.shared.isGuest {
                    Section {
                        Button("Add email login") { showingLogin = true }
                    } footer: {
                        Text("Add a login to keep access to this profile on another device.")
                    }
                } else {
                    Section {
                        if let email = AuthService.shared.currentEmail {
                            LabeledContent("Email", value: email)
                        }
                        Button("Reset password") { showingLogin = true }
                        Button("Sign out", role: .destructive) { confirmingSignOut = true }
                    }
                }

                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.pink)
                }
            }
            .navigationTitle("Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showingLogin) {
                LoginView(
                    mode: AuthService.shared.isGuest ? .linkGuest : .resetPassword,
                    email: AuthService.shared.currentEmail ?? "",
                    embedded: true
                )
            }
            .confirmationDialog("Sign out of Spawne?", isPresented: $confirmingSignOut, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) {
                    do {
                        try AuthService.shared.signOut()
                        dismiss()
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            }
        }
    }
}
