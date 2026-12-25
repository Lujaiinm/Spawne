import SwiftUI

struct ContentView: View {
    @ObservedObject private var store = DropStore.shared
    @ObservedObject private var inbox = InboxStore.shared
    @Environment(\.scenePhase) private var phase
    @State private var selectedTab = 4
    @State private var requestedChatHandle: String?
    @State private var requestedChatID: String?
    @State private var activeDestination: PlayHubView.Destination?

    private var homeTab: some View {
        HomeFeedView()
            .tabItem {
                Label("Home", systemImage: "house")
            }
            .tag(0)
    }

    private var socialTab: some View {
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
    }

    private var playTab: some View {
        PlayHubView()
            .tabItem {
                Label("Play", systemImage: "gamecontroller")
            }
            .tag(2)
    }

    private var inboxTab: some View {
        MessagesView(requestedHandle: $requestedChatHandle, requestedChatID: $requestedChatID)
            .tabItem {
                Label("Inbox", systemImage: "bubble.left")
            }
            .badge(inbox.unreadNotifications)
            .tag(3)
    }

    private var profileTab: some View {
        ProfileView()
            .tabItem {
                Label("Profile", systemImage: "person.crop.circle")
            }
            .tag(4)
    }

    private var tabs: some View {
        TabView(selection: $selectedTab) {
            homeTab
            socialTab
            playTab
            inboxTab
            profileTab
        }
        .tint(store.palette.first ?? PT.accent)
    }

    private var tabsWithInbox: some View {
        tabs
            .toast($inbox.toast) { data in
                inbox.open(data)
            }
            .onChange(of: inbox.pendingChatId) { _, chatId in
                guard let chatId else { return }
                selectedTab = 3
                requestedChatID = chatId
                inbox.pendingChatId = nil
            }
    }

    private var issueIsShown: Binding<Bool> {
        Binding(
            get: { store.issue != nil },
            set: { shown in
                if !shown {
                    store.issue = nil
                }
            }
        )
    }

    var body: some View {
        tabsWithInbox
            .task {
                store.start()
                inbox.start()
                while !Task.isCancelled {
                    store.refreshDay()
                    try? await Task.sleep(for: .seconds(15))
                }
            }
            .task {
                // Existing profiles may have saved a status before shared activity was added.
                try? await ProfileAndTournamentService.shared.synchronizeActivityStatus()
            }
            .onChange(of: phase) { _, phase in
                if phase == .active {
                    store.refreshDay()
                }
            }
            .alert("Daily Drop & Rewards", isPresented: issueIsShown) {
                Button("Retry") { store.retry() }
                Button("Close", role: .cancel) {}
            } message: {
                Text(store.issue ?? "")
            }
            .preferredColorScheme(.dark)
    }
}

#Preview {
    ContentView()
        .preferredColorScheme(.dark)
}
