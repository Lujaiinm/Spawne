import SwiftUI

struct ContentView: View {
    @ObservedObject private var store = DropStore.shared
    @Environment(\.scenePhase) private var phase
    @State private var selectedTab = 4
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
                onMessage: { _ in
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
        .tint(store.palette.first ?? PT.accent)
        .task {
            store.start()
            while !Task.isCancelled {
                store.refreshDay()
                try? await Task.sleep(for: .seconds(15))
            }
        }
        .onChange(of: phase) { _, phase in
            if phase == .active { store.refreshDay() }
        }
        .alert("Daily Drop & Rewards", isPresented: Binding(
            get: { store.issue != nil },
            set: { if !$0 { store.issue = nil } }
        )) {
            Button("Retry") { store.retry() }
            Button("Close", role: .cancel) {}
        } message: { Text(store.issue ?? "") }
        .preferredColorScheme(.dark)
    }
}

#Preview {
    ContentView()
        .preferredColorScheme(.dark)
}
