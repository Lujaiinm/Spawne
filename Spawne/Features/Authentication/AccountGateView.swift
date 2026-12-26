import FirebaseAuth
import SwiftUI

struct AccountGateView: View {
    @State private var userID: String?
    @State private var suggestedGamertag: String?
    @State private var didResolveSession = false
    @State private var listener: AuthStateDidChangeListenerHandle?

    var body: some View {
        Group {
            if !didResolveSession {
                ProgressView("Opening Spawne…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(PT.bg.ignoresSafeArea())
            } else if let userID {
                if let suggestedGamertag {
                    NavigationStack {
                        GamertagSettingsView(
                            suggestion: suggestedGamertag,
                            onSaved: { _ in self.suggestedGamertag = nil },
                            onSkip: { self.suggestedGamertag = nil }
                        )
                    }
                } else {
                    ContentView().id(userID)
                }
            } else {
                WelcomeView()
            }
        }
        .preferredColorScheme(ThemeManager.shared.appearance.colorScheme)
        .onAppear {
            guard listener == nil else { return }
            listener = Auth.auth().addStateDidChangeListener { _, user in
                let nextUserID = user?.uid
                Task { @MainActor in
                    guard listener != nil, Auth.auth().currentUser?.uid == nextUserID else { return }
                    if userID != nextUserID {
                        InboxStore.shared.stop()
                        DropStore.shared.endAccountSession()
                        suggestedGamertag = nextUserID == nil ? nil : AuthService.shared.takeRegistrationGamertag()
                        userID = nextUserID
                    }
                    didResolveSession = true
                }
            }
        }
        .onDisappear {
            if let listener { Auth.auth().removeStateDidChangeListener(listener) }
            listener = nil
        }
    }
}
