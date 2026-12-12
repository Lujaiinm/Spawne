import SwiftUI
import FirebaseCore

@main
struct SpawneApp: App {
    init() {
        // Keep one @main application entry point and configure Firebase before any view uses it.
        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
