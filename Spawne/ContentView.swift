import SwiftUI

struct ContentView: View {
    @State private var selectedTab = 4
    @State private var requestedChatHandle: String?
    @State private var activeDestination: PlayHubView.Destination?

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeFeedView(selectedTab: $selectedTab)
                .tabItem {
                    Label("Home", systemImage: "house")
                }
                .tag(0)

            FriendsListView(
                onJoin: { _ in
                    selectedTab = 2
                },
                onMessage: { handle in
                    requestedChatHandle = handle
                    selectedTab = 3
                }
            )
            .tabItem {
                Label("Social", systemImage: "person.2")
            }
            .tag(1)

            NavigationStack {
                PlayHubView { destination in
                    activeDestination = destination
                }
                .navigationDestination(item: $activeDestination) { destination in
                    switch destination {
                    case .gameLibrary:
                        DiscoverView()
                    case .dailyDrop:
                        DailyDropView()
                    case .rewards:
                        RewardsView()
                    case .bracket:
                        TournamentView(selectedTab: $selectedTab)
                    }
                }
            }
            .tabItem {
                Label("Play", systemImage: "gamecontroller")
            }
            .tag(2)

            MessagesView(requestedHandle: $requestedChatHandle)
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
