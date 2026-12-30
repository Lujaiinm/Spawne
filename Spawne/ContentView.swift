import SwiftUI

struct ContentView: View {
    @ObservedObject private var store = DropStore.shared
    @ObservedObject private var inbox = InboxStore.shared
    @ObservedObject private var screenTime = ScreenTimeTracker.shared
    @ObservedObject private var reminders = StreakReminderService.shared

    @Environment(\.scenePhase) private var phase

    private let playerSync = PlayerSync.shared
    @State private var selectedTab = 4
    @State private var requestedChatHandle: String?
    @State private var requestedChatID: String?
    @State private var activeDestination: PlayHubView.Destination?
    @State private var showScreenTimeAlert = false
    @State private var showScreenTimeWarning = false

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
        MessagesView(
            requestedHandle: $requestedChatHandle,
            requestedChatID: $requestedChatID
        )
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
        // A new account starts on Play, which asks for a name and games first.
        .onChange(of: playerSync.needsSetup, initial: true) { _, needsSetup in
            if needsSetup { selectedTab = 2 }
        }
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
            // A tapped streak reminder opens the Play tab, which then shows the Daily Drop.
            .onChange(of: reminders.openCount, initial: true) { _, count in
                if count > 0 { selectedTab = 2 }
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

                if phase == .active {
                    await screenTime.startTracking()
                }

                while !Task.isCancelled {
                    store.refreshDay()

                    do {
                        try await Task.sleep(for: .seconds(15))
                    } catch {
                        break
                    }
                }
            }
            .task {
                if phase == .active {
                    ActivityPresenceController.shared.enterForeground()
                }
            }
            .onChange(of: phase) { _, newPhase in
                switch newPhase {
                case .active:
                    ActivityPresenceController.shared.enterForeground()
                    store.refreshDay()

                    Task {
                        await screenTime.startTracking()
                        await screenTime.refresh()
                    }

                case .inactive:
                    screenTime.stopTracking()

                case .background:
                    ActivityPresenceController.shared.leaveForeground()
                    screenTime.stopTracking()

                @unknown default:
                    screenTime.stopTracking()
                }
            }
            .onReceive(
                NotificationCenter.default.publisher(
                    for: .spawneScreenTimeWarning
                )
            ) { _ in
                showScreenTimeWarning = true
            }
            .onReceive(
                NotificationCenter.default.publisher(
                    for: .spawneScreenTimeLimitReached
                )
            ) { _ in
                showScreenTimeAlert = true
            }
            .alert(
                "Screen-Time Reminder",
                isPresented: $showScreenTimeWarning
            ) {
                Button("Continue", role: .cancel) {}
            } message: {
                Text(
                    "You've used 80% of your daily Spawne limit (\(screenTime.formattedUsage) of \(screenTime.formattedLimit)). Consider taking a short break."
                )
            }
            .alert(
                "Daily Screen-Time Limit",
                isPresented: $showScreenTimeAlert
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(
                    "You've reached your daily Spawne usage limit of \(screenTime.formattedLimit). Consider taking a break."
                )
            }
            .alert("Daily Drop & Rewards", isPresented: issueIsShown) {
                Button("Retry") {
                    store.retry()
                }

                Button("Close", role: .cancel) {}
            } message: {
                Text(store.issue ?? "")
            }
            .onDisappear {
                ActivityPresenceController.shared.leaveForeground()
                screenTime.stopTracking()
            }
    }
}

#Preview {
    ContentView()
        .preferredColorScheme(.dark)
}
