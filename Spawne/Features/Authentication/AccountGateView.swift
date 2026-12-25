import FirebaseAuth
import SwiftUI

struct AccountGateView: View {
    @State private var userID: String?
    @State private var didResolveSession = false
    @State private var listener: AuthStateDidChangeListenerHandle?

    var body: some View {
        Group {
            if !didResolveSession {
                ProgressView("Opening Spawne…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(red: 0.06, green: 0.05, blue: 0.10))
            } else if let userID {
                ContentView().id(userID)
            } else {
                LoginView()
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            guard listener == nil else { return }
            listener = Auth.auth().addStateDidChangeListener { _, user in
                let nextUserID = user?.uid
                Task { @MainActor in
                    guard listener != nil, Auth.auth().currentUser?.uid == nextUserID else { return }
                    if userID != nextUserID {
                        InboxStore.shared.stop()
                        DropStore.shared.endAccountSession()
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
