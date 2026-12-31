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
    @State private var requestedPostID: String?
    @State private var activeDestination: PlayHubView.Destination?

    @State private var showScreenTimeAlert = false
    @State private var showScreenTimeWarning = false

    // Wellness Break
    @State private var showBreakReminder = false
    @State private var showWellnessRewardResult = false
    @State private var wellnessRewardMessage = ""

    private var homeTab: some View {
        HomeFeedView(requestedPostID: $requestedPostID)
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
            requestedChatID: $requestedChatID,
            onOpenPost: { postId in
                requestedPostID = postId
                selectedTab = 0
            }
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
        .onChange(of: playerSync.needsSetup, initial: true) { _, needsSetup in
            if needsSetup {
                selectedTab = 2
            }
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
            .onChange(of: reminders.openCount, initial: true) { _, count in
                if count > 0 {
                    selectedTab = 2
                }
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

            // Screen-Time Warning
            .onReceive(
                NotificationCenter.default.publisher(
                    for: .spawneScreenTimeWarning
                )
            ) { _ in
                showScreenTimeWarning = true
            }

            // Screen-Time Limit
            .onReceive(
                NotificationCenter.default.publisher(
                    for: .spawneScreenTimeLimitReached
                )
            ) { _ in
                showScreenTimeAlert = true
            }

            // Wellness Break Reminder
            .onReceive(
                NotificationCenter.default.publisher(
                    for: .spawneBreakReminder
                )
            ) { _ in
                showBreakReminder = true
            }

            // 80% Warning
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

            // Daily Limit Reached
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

            // Wellness Break Confirmation
            .alert(
                "Time for a Break!",
                isPresented: $showBreakReminder
            ) {
                Button("I took a break") {
                    claimWellnessReward()
                }

                Button("Snooze") {
                    screenTime.snoozeBreakReminder()
                }

                Button("Not now", role: .cancel) {}
            } message: {
                Text(
                    "You've been using Spawne for a while. Take a short break to rest your eyes and recharge. Confirm your break to earn 20 SP once per day!"
                )
            }

            // Wellness Reward Result
            .alert(
                "Wellness Reward",
                isPresented: $showWellnessRewardResult
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(wellnessRewardMessage)
            }

            // Daily Drop Error
            .alert(
                "Daily Drop & Rewards",
                isPresented: issueIsShown
            ) {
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

    // MARK: - Claim Wellness Reward

    private func claimWellnessReward() {
        Task {
            do {
                try await store.claimWellnessBreakReward()

                wellnessRewardMessage =
                    "Great job! You've earned 20 SP for taking a healthy break."

            } catch {
                wellnessRewardMessage = error.localizedDescription
            }

            showWellnessRewardResult = true
        }
    }
}

#Preview {
    ContentView()
        .preferredColorScheme(.dark)
}
