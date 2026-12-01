import SwiftUI

struct ContentView: View {
    @State private var selectedTab = 4 // Starts on Profile so you can see your Settings right away

    var body: some View {
        TabView(selection: $selectedTab) {
            // Tab 1: Home (Naba's Feed)
            Text("Home Feed (Naba)")
                .tabItem {
                    Label("Home", systemImage: "house")
                }
                .tag(0)

            // Tab 2: Social (Aesha & Yara)
            Text("Social & Friends (Aesha / Yara)")
                .tabItem {
                    Label("Social", systemImage: "person.2")
                }
                .tag(1)

            // Tab 3: Play & Tournaments (Your Feature 9 + Aesha's Lobbies)
            TournamentsView()
                .tabItem {
                    Label("Play", systemImage: "gamecontroller")
                }
                .tag(2)

            // Tab 4: Inbox (Marwa's Live Chat)
            Text("Inbox & Messages (Marwa)")
                .tabItem {
                    Label("Inbox", systemImage: "bubble.left")
                }
                .tag(3)

            // Tab 5: Profile & Settings (Your Feature 1)
            SettingsView()
                .tabItem {
                    Label("Profile", systemImage: "line.3.horizontal")
                }
                .tag(4)
        }
        .tint(Color(red: 0.42, green: 0.17, blue: 0.85)) // #6C2BD9 Cyber Violet
        .preferredColorScheme(.dark)
    }
}

#Preview {
    ContentView()
        .preferredColorScheme(.dark)
}
