import SwiftUI

struct ContentView: View {
    @State private var selectedTab = 4

    var body: some View {
        TabView(selection: $selectedTab) {
            Text("Home Feed (Naba)")
                .tabItem {
                    Label("Home", systemImage: "house")
                }
                .tag(0)

            Text("Social & Friends (Aesha / Yara)")
                .tabItem {
                    Label("Social", systemImage: "person.2")
                }
                .tag(1)

            TournamentsView()
                .tabItem {
                    Label("Play", systemImage: "gamecontroller")
                }
                .tag(2)

            // Tab 4: Inbox (Marwa's Live Chat)
            MessagesView()
                .tabItem {
                    Label("Inbox", systemImage: "bubble.left")
                }
                .tag(3)

            ProfileView()
                .tabItem {
                    Label("Profile", systemImage: "line.3.horizontal")
                }
                .tag(4)
        }
        .tint(Color(red: 0.42, green: 0.17, blue: 0.85))
        .preferredColorScheme(.dark)
    }
}

#Preview {
    ContentView()
        .preferredColorScheme(.dark)
}
