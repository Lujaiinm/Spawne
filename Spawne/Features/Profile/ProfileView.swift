import SwiftUI
import FirebaseFirestore
import PhotosUI
import UIKit

// MARK: - Profile

struct ProfileView: View {
    @ObservedObject private var dropStore = DropStore.shared
    @ObservedObject private var screenTime = ScreenTimeTracker.shared

    @State private var profile = UserProfileModel()
    @State private var profileLoaded = false
    @State private var profileError: String?
    @State private var showEdit = false
    @State private var showAccount = false
    @State private var showGuardian = false
    @State private var canHostTournaments = false
    @State private var canAdministerTournaments = false

    @Environment(\.scenePhase) private var scenePhase

    @State private var libraryGames: [DiscoverView.Game]?
    @State private var libraryError: String?
    @State private var activityStatus: PlayerActivityStatus = .offline
    @State private var activityPresence: PlayerPresence?
    @State private var activityListener: ListenerRegistration?
    @State private var activitySession = UUID()
    @State private var activityExpiresAt: Date?

    // Screen-Time Guardian
    @State private var dailyLimit = 3.0
    @State private var guardianEnabled = true
    @State private var guardianSettingsLoaded = false
    @State private var isSavingGuardian = false
    @State private var guardianError: String?
    @State private var guardianSaveTask: Task<Void, Never>?

    // Break Reminder Settings
    @State private var breakIntervalMinutes = 60
    @State private var quietHoursEnabled = false
    @State private var quietHoursStartTime = Calendar.current.date(
        from: DateComponents(hour: 22, minute: 0)
    ) ?? Date()
    @State private var quietHoursEndTime = Calendar.current.date(
        from: DateComponents(hour: 8, minute: 0)
    ) ?? Date()
    @State private var snoozeMinutes = 15

    var body: some View {
        NavigationStack {
            ZStack {
                PTBackground()

                VStack(spacing: 0) {
                    PTHeader(
                        caption: "Player card",
                        title: "Profile",
                        action: (
                            label: "Account settings",
                            icon: "gearshape",
                            perform: { showAccount = true }
                        )
                    )

                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 28) {
                            playerCard

                            PetProfileCard(
                                streak: dropStore.streakCount,
                                best: dropStore.bestStreakCount,
                                state: dropStore.streakState,
                                outfit: dropStore.petOutfit
                            )

                            PastPetsSection(pets: dropStore.rememberedPets)

                            if let profileError {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(profileError)
                                        .foregroundColor(PT.danger)

                                    Button("Retry") {
                                        Task { await loadProfile() }
                                    }
                                    .tint(PT.accent)
                                }
                            }

                            playerOverview
                            favoriteGames
                            wishlist
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
                        .padding(.bottom, 110)
                    }
                }
            }
            .task { await observeLibrary() }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showEdit) {
                EditProfileView(profile: $profile)
            }
            .navigationDestination(isPresented: $showAccount) {
                AccountSettingsView()
            }
            .sheet(isPresented: $showGuardian) {
                NavigationStack {
                    ScrollView {
                        screenTimeGuardian
                            .padding(20)
                    }
                    .background {
                        PTBackground()
                    }
                    .navigationTitle("Screen-Time Guardian")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") {
                                showGuardian = false
                            }
                        }
                    }
                }
            }
            .task {
                await loadProfile()
            }
            .task(id: scenePhase) {
                if scenePhase == .active {
                    await refreshStaffTools()
                }
            }
            .task {
                await loadProfileSettings()
            }
            .task {
                await observeActivity()

                while !Task.isCancelled {
                    if let activityPresence {
                        activityStatus = activityPresence.effectiveStatus
                    }

                    do {
                        try await Task.sleep(for: .seconds(1))
                    } catch {
                        break
                    }
                }
            }
            .onDisappear {
                guardianSaveTask?.cancel()
                activitySession = UUID()
                activityListener?.remove()
                activityListener = nil
            }
            .onChange(of: dailyLimit) { _, _ in
                scheduleGuardianSave()
            }
            .onChange(of: guardianEnabled) { _, _ in
                scheduleGuardianSave()
            }
            .onChange(of: breakIntervalMinutes) { _, _ in
                scheduleGuardianSave()
            }
            .onChange(of: quietHoursEnabled) { _, _ in
                scheduleGuardianSave()
            }
            .onChange(of: quietHoursStartTime) { _, _ in
                scheduleGuardianSave()
            }
            .onChange(of: quietHoursEndTime) { _, _ in
                scheduleGuardianSave()
            }
            .onChange(of: snoozeMinutes) { _, _ in
                scheduleGuardianSave()
            }
        }
    }

    // MARK: - Load Profile

    private func loadProfile() async {
        profileError = nil

        do {
            profile = try await ProfileAndTournamentService.shared.loadProfile()
            profileLoaded = true
        } catch {
            profileError = error.localizedDescription
        }
    }

    // MARK: - Load Profile Settings

    @MainActor
    private func loadProfileSettings() async {
        do {
            let uid = try await AuthService.shared.signInIfNeeded()

            let document = try await Firestore.firestore()
                .collection("users")
                .document(uid)
                .getDocument()

            let data = document.data() ?? [:]

            if let savedLimit = data["dailyScreenTimeLimit"] as? NSNumber {
                dailyLimit = min(max(savedLimit.doubleValue, 1), 8)
            }

            guardianEnabled = data["guardianEnabled"] as? Bool ?? true

            breakIntervalMinutes = data["breakIntervalMinutes"] as? Int ?? 60
            quietHoursEnabled = data["quietHoursEnabled"] as? Bool ?? false

            let startMinute = data["quietHoursStartMinute"] as? Int ?? 1320
            let endMinute = data["quietHoursEndMinute"] as? Int ?? 480

            quietHoursStartTime = timeDate(from: startMinute)
            quietHoursEndTime = timeDate(from: endMinute)

            snoozeMinutes = data["snoozeMinutes"] as? Int ?? 15

            guardianSettingsLoaded = true

        } catch {
            guardianSettingsLoaded = true
            guardianError = "Couldn't load your settings."

            print(
                "Error loading profile settings: \(error.localizedDescription)"
            )
        }
    }

    private func timeDate(from minute: Int) -> Date {
        var components = DateComponents()
        components.hour = minute / 60
        components.minute = minute % 60

        return Calendar.current.date(from: components) ?? Date()
    }

    private func minuteOfDay(from date: Date) -> Int {
        let components = Calendar.current.dateComponents(
            [.hour, .minute],
            from: date
        )

        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    // MARK: - Observe Activity

    @MainActor
    private func observeActivity() async {
        activityListener?.remove()
        activityPresence = nil
        activityStatus = .offline
        activityExpiresAt = nil

        let token = UUID()
        activitySession = token

        do {
            let uid = try await AuthService.shared.signInIfNeeded()

            guard !Task.isCancelled, activitySession == token else {
                return
            }

            activityListener = Firestore.firestore()
                .collection("users")
                .document(uid)
                .addSnapshotListener { snapshot, error in
                    let presence = snapshot.flatMap { $0.data() }
                        .map { PlayerPresence(profile: $0) }

                    Task { @MainActor in
                        guard activitySession == token,
                              AuthService.shared.currentUserId == uid else {
                            return
                        }

                        activityPresence = error == nil ? presence : nil
                        activityStatus = activityPresence?.effectiveStatus ?? .offline
                        activityExpiresAt = activityPresence?.expiresAt
                    }
                }

        } catch {
            print("Unable to observe activity: \(error.localizedDescription)")
        }
    }

    // MARK: - Schedule Guardian Save

    private func scheduleGuardianSave() {
        guard guardianSettingsLoaded else { return }

        guardianSaveTask?.cancel()

        guardianSaveTask = Task {
            try? await Task.sleep(for: .milliseconds(500))

            guard !Task.isCancelled else { return }

            await saveGuardianSettings()
        }
    }

    // MARK: - Save Guardian Settings

    @MainActor
    private func saveGuardianSettings() async {
        guard guardianSettingsLoaded else { return }

        isSavingGuardian = true
        guardianError = nil

        await screenTime.updateSettings(
            dailyLimit: dailyLimit,
            enabled: guardianEnabled,
            breakInterval: breakIntervalMinutes,
            quietHoursEnabled: quietHoursEnabled,
            quietStartMinute: minuteOfDay(from: quietHoursStartTime),
            quietEndMinute: minuteOfDay(from: quietHoursEndTime),
            snooze: snoozeMinutes
        )

        if let error = screenTime.loadError {
            guardianError = error
        }

        isSavingGuardian = false
    }

    // MARK: - Player Card

    private var playerCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProfilePhoto(url: profile.bannerURL) {
                PTBanner()
            }
            .frame(height: 120)

            HStack(alignment: .top) {
                Button {
                    showEdit = true
                } label: {
                    ProfilePhoto(url: profile.avatarURL) {
                        PTAvatar(size: 88)
                    }
                    .frame(width: 88, height: 88)
                    .clipShape(Circle())
                    .overlay(alignment: .bottomTrailing) {
                        if profile.avatarURL?.isEmpty != false {
                            Image(systemName: "plus")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 28, height: 28)
                                .background(
                                    profile.theme.tint,
                                    in: Circle()
                                )
                                .overlay {
                                    Circle().strokeBorder(
                                        dropStore.theme.cardColor,
                                        lineWidth: 2
                                    )
                                }
                                .offset(x: 3, y: 3)
                        }
                    }
                    .contentShape(.interaction, Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!profileLoaded)
                .accessibilityLabel(
                    profile.avatarURL?.isEmpty != false
                    ? "Add profile photo"
                    : "Edit profile photo"
                )
                .offset(y: -44)

                Spacer()

                Button {
                    showEdit = true
                } label: {
                    Text("Edit profile")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(PT.text)
                        .padding(.horizontal, 16)
                        .frame(height: 38)
                        .background(
                            Capsule().fill(PT.text.opacity(0.06))
                        )
                        .overlay {
                            Capsule().stroke(PT.stroke, lineWidth: 1)
                        }
                }
                .disabled(!profileLoaded)
                .padding(.top, 6)
            }
            .padding(.horizontal, 16)
            .frame(height: 44)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(
                        profile.displayName.isEmpty
                        ? "Player"
                        : profile.displayName
                    )
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(PT.text)

                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(PT.verified)
                }

                let subtitle = [
                    profile.gamertag,
                    profile.location
                ].filter { !$0.isEmpty }

                if !subtitle.isEmpty {
                    Text(subtitle.joined(separator: " · "))
                        .font(.system(size: 15))
                        .foregroundColor(PT.textSecondary)
                }

                if activityPresence != nil {
                    StatusBadgeView(status: activityStatus)
                        .padding(.top, 2)
                } else {
                    Text("Checking activity…")
                        .font(.caption)
                        .foregroundStyle(PT.textSecondary)
                }

                if profile.bio.isEmpty {
                    Button {
                        showEdit = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .bold))

                            Text("Add a bio")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundColor(PT.accent)
                    }
                    .disabled(!profileLoaded)
                    .padding(.top, 4)
                } else {
                    Text(profile.bio)
                        .font(.system(size: 14))
                        .foregroundColor(PT.text.opacity(0.85))
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)

            if !profile.showcaseBadges.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(
                            profile.showcaseBadges,
                            id: \.self
                        ) { badge in
                            Label(badge, systemImage: "medal")
                                .font(.caption)
                                .foregroundStyle(
                                    PT.adaptive(
                                        profile.theme.tint,
                                        light: PT.text
                                    )
                                )
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }

            statsRow
                .padding(16)
        }
        .clipShape(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
        .ptCard(
            radius: 28,
            stroke: profile.theme.tint.opacity(0.45)
        )
    }

    private var statsRow: some View {
        ProfileFriendsStats()
            .frame(height: 58)
            .background(
                RoundedRectangle(
                    cornerRadius: 16,
                    style: .continuous
                )
                .fill(PT.text.opacity(0.03))
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: 16,
                    style: .continuous
                )
                .stroke(PT.stroke, lineWidth: 1)
            )
    }

    // MARK: - Player Overview

    private var playerOverview: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Player overview")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(PT.text)

            VStack(spacing: 0) {
                NavigationLink {
                    DiscoverView()
                } label: {
                    overviewRow(
                        "books.vertical",
                        Color(red: 0.55, green: 0.50, blue: 0.98),
                        "Game library",
                        librarySubtitle
                    )
                }
                .buttonStyle(.plain)

                divider

                NavigationLink {
                    RewardsView()
                } label: {
                    overviewRow(
                        "gift",
                        Color(red: 0.98, green: 0.68, blue: 0.35),
                        "Rewards & collections",
                        "\(dropStore.points.formatted()) SP"
                    )
                }
                .buttonStyle(.plain)

                divider

                NavigationLink {
                    ActivityStatusView(
                        selectedStatus: $activityStatus,
                        statusExpiresAt: $activityExpiresAt
                    )
                } label: {
                    overviewRow(
                        "circle.lefthalf.filled",
                        Color(
                            red: 0,
                            green: 245/255,
                            blue: 212/255
                        ),
                        "Activity status",
                        activityPresence == nil
                        ? "Checking…"
                        : activityStatus.rawValue
                    )
                }
                .buttonStyle(.plain)

                divider

                Button {
                    showGuardian = true
                } label: {
                    overviewRow(
                        "checkmark.shield",
                        Color(red: 0.55, green: 0.75, blue: 0.95),
                        "Screen-Time Guardian",
                        "Daily limit and reminder settings"
                    )
                }
                .buttonStyle(.plain)

                if canHostTournaments || canAdministerTournaments {
                    divider

                    NavigationLink {
                        TournamentView(staffTools: true)
                    } label: {
                        overviewRow(
                            "gearshape",
                            Color(red: 0.30, green: 0.80, blue: 0.90),
                            staffTitle,
                            canAdministerTournaments
                            ? "Manage registration and brackets"
                            : "Create and edit your tournaments"
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .ptCard(radius: 20)
        }
    }

    private var staffTitle: String {
        if canHostTournaments && canAdministerTournaments {
            return "Host & Admin tools"
        }

        return canAdministerTournaments
        ? "Admin tools"
        : "Game Host tools"
    }

    private func refreshStaffTools() async {
        let auth = AuthService.shared

        guard let uid = auth.currentUserId,
              auth.currentEmail != nil,
              !auth.isGuest else {
            canHostTournaments = false
            canAdministerTournaments = false
            return
        }

        let access = try? await auth.tournamentAccess(refresh: true)

        guard !Task.isCancelled,
              auth.currentUserId == uid else {
            return
        }

        canHostTournaments = access?.canHost == true
        canAdministerTournaments = access?.isAdmin == true
    }

    private var divider: some View {
        Rectangle()
            .fill(PT.stroke)
            .frame(height: 1)
    }

    private func overviewRow(
        _ icon: String,
        _ tint: Color,
        _ title: String,
        _ subtitle: String
    ) -> some View {
        HStack(spacing: 14) {
            PTIconTile(
                systemName: icon,
                tint: PT.adaptive(
                    tint,
                    light: tint.mix(with: .black, by: 0.45)
                )
            )

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(PT.text)

                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(PT.textSecondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(PT.textSecondary)
        }
        .padding(.horizontal, 14)
        .frame(height: 62)
    }

    // MARK: - Screen-Time Guardian

    private var screenTimeGuardian: some View {
        VStack(alignment: .leading, spacing: 18) {

            HStack(spacing: 10) {
                Image(systemName: "clock.fill")
                    .foregroundColor(PT.accent)

                Text("Screen-Time Guardian")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(PT.text)

                Spacer()

                if isSavingGuardian {
                    ProgressView()
                        .tint(PT.accent)
                        .scaleEffect(0.8)
                } else if guardianSettingsLoaded && guardianError == nil {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                        .font(.system(size: 15))
                }
            }

            Text("Manage your gaming time and build healthy habits.")
                .font(.system(size: 12))
                .foregroundColor(PT.textSecondary)

            // Today's Usage
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Today's Usage")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(PT.text)

                    Spacer()

                    Text(screenTime.formattedUsage)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(PT.accent)
                        .monospacedDigit()
                }

                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(PT.text.opacity(0.08))

                        Capsule()
                            .fill(
                                screenTime.hasReachedLimit
                                ? PT.danger
                                : PT.accent
                            )
                            .frame(
                                width: geometry.size.width
                                * min(max(screenTime.progress, 0), 1)
                            )
                    }
                }
                .frame(height: 9)

                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Daily limit")
                            .font(.system(size: 10))
                            .foregroundColor(PT.textSecondary)

                        Text(screenTime.formattedLimit)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(PT.text)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 4) {
                        Text("Remaining")
                            .font(.system(size: 10))
                            .foregroundColor(PT.textSecondary)

                        Text(screenTime.formattedRemaining)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(
                                screenTime.hasReachedLimit
                                ? PT.danger
                                : PT.accent
                            )
                    }
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(PT.text.opacity(0.035))
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(PT.stroke, lineWidth: 1)
            }

            if screenTime.hasReachedLimit && guardianEnabled {
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(PT.danger)

                    Text("You've reached your daily gaming limit. Consider taking a break.")
                        .font(.system(size: 12))
                        .foregroundColor(PT.text)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    PT.danger.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 12)
                )
            }

            // Daily Limit
            HStack {
                Text("Daily Screen-Time Limit")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(PT.text)

                Spacer()

                Text("\(dailyLimit, specifier: "%.1f") hours")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(PT.accent)
            }

            Slider(
                value: $dailyLimit,
                in: 1...8,
                step: 0.5
            )
            .tint(PT.accent)
            .disabled(!guardianEnabled || !guardianSettingsLoaded)

            HStack {
                Text("1 hour")
                Spacer()
                Text("8 hours")
            }
            .font(.system(size: 10))
            .foregroundColor(PT.textSecondary)

            divider

            // Enable Guardian
            Toggle(isOn: $guardianEnabled) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Enable Guardian")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(PT.text)

                    Text("Enable your screen-time settings.")
                        .font(.system(size: 11))
                        .foregroundColor(PT.textSecondary)
                }
            }
            .tint(PT.accent)
            .disabled(!guardianSettingsLoaded)

            divider

            // Break Reminder Interval
            VStack(alignment: .leading, spacing: 10) {
                Text("Break Reminder Interval")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(PT.text)

                Text("Choose how often Spawne reminds you to take a break.")
                    .font(.system(size: 11))
                    .foregroundColor(PT.textSecondary)

                Picker(
                    "Reminder interval",
                    selection: $breakIntervalMinutes
                ) {
                    ForEach(
                        [15, 30, 45, 60, 90, 120, 180],
                        id: \.self
                    ) { minutes in
                        Text("\(minutes) minutes")
                            .tag(minutes)
                    }
                }
                .tint(PT.accent)
                .disabled(!guardianEnabled || !guardianSettingsLoaded)
            }

            divider

            // Quiet Hours
            Toggle(isOn: $quietHoursEnabled) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Quiet Hours")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(PT.text)

                    Text("Pause Guardian reminders during selected hours.")
                        .font(.system(size: 11))
                        .foregroundColor(PT.textSecondary)
                }
            }
            .tint(PT.accent)
            .disabled(!guardianEnabled || !guardianSettingsLoaded)

            if quietHoursEnabled {
                VStack(alignment: .leading, spacing: 12) {
                    DatePicker(
                        "Start time",
                        selection: $quietHoursStartTime,
                        displayedComponents: .hourAndMinute
                    )
                    .tint(PT.accent)

                    DatePicker(
                        "End time",
                        selection: $quietHoursEndTime,
                        displayedComponents: .hourAndMinute
                    )
                    .tint(PT.accent)
                }
                .font(.system(size: 12))
                .foregroundColor(PT.text)
                .disabled(!guardianEnabled || !guardianSettingsLoaded)
            }

            divider

            // Snooze Duration
            VStack(alignment: .leading, spacing: 10) {
                Text("Snooze Duration")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(PT.text)

                Picker(
                    "Snooze duration",
                    selection: $snoozeMinutes
                ) {
                    ForEach(
                        [5, 10, 15, 20, 30, 45, 60],
                        id: \.self
                    ) { minutes in
                        Text("\(minutes) minutes")
                            .tag(minutes)
                    }
                }
                .tint(PT.accent)
                .disabled(!guardianEnabled || !guardianSettingsLoaded)
            }

            // Wellness Reward
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "heart.fill")
                    .foregroundColor(PT.accent)

                Text("Earn 20 SP once per day when you confirm that you took a healthy break after a reminder.")
                    .font(.system(size: 11))
                    .foregroundColor(PT.textSecondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PT.accent.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 12)
            )

            if let guardianError {
                HStack(spacing: 7) {
                    Image(systemName: "exclamationmark.circle.fill")

                    Text(guardianError)
                        .font(.system(size: 11))
                }
                .foregroundColor(.red)
            }

            if let loadError = screenTime.loadError {
                HStack(spacing: 7) {
                    Image(systemName: "exclamationmark.circle.fill")

                    Text(loadError)
                        .font(.system(size: 11))
                }
                .foregroundColor(.red)
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "info.circle.fill")
                    .foregroundColor(PT.accent)

                Text("Spawne tracks time spent inside the app while it is open. It does not monitor or block other apps on your device.")
                    .font(.system(size: 11))
                    .foregroundColor(PT.textSecondary)
            }
        }
        .padding(16)
        .ptCard(radius: 20)
        .task {
            await screenTime.refresh()
        }
    }

    // MARK: - Favorite Games

    private var librarySubtitle: String {
        if libraryError != nil {
            return "Open library to retry"
        }

        guard let count = libraryGames?
            .filter({ $0.collection == "library" }).count else {
            return "Loading library…"
        }

        return count == 1
        ? "1 game in your library"
        : "\(count) games in your library"
    }

    private func observeLibrary() async {
        libraryError = nil

        do {
            let uid = try await AuthService.shared.signInIfNeeded()
            try Task.checkCancellation()

            let (updates, continuation) =
                AsyncThrowingStream<[DiscoverView.Game], Error>
                .makeStream(bufferingPolicy: .bufferingNewest(1))

            let listener = DiscoverView.Game.libraryQuery(for: uid)
                .addSnapshotListener { snapshot, error in
                    if let error {
                        continuation.finish(throwing: error)
                    } else if let snapshot {
                        continuation.yield(
                            DiscoverView.Game.fromLibrarySnapshot(snapshot)
                        )
                    }
                }

            defer { listener.remove() }

            for try await games in updates {
                guard !Task.isCancelled,
                      AuthService.shared.currentUserId == uid else {
                    return
                }

                libraryGames = games
            }

        } catch {
            guard !Task.isCancelled else { return }

            libraryGames = nil
            libraryError = error.localizedDescription
        }
    }

    @ViewBuilder
    private var wishlist: some View {
        if let games = libraryGames?
            .filter({ $0.collection == "wishlist" }),
           let first = games.first {

            NavigationLink {
                DiscoverView(showWishlist: true)
            } label: {
                HStack(spacing: 12) {
                    PTIconTile(
                        systemName: "bookmark.heart",
                        tint: PT.accent
                    )

                    VStack(alignment: .leading, spacing: 4) {
                        Text("My wishlist")
                            .font(.headline)
                            .foregroundStyle(PT.text)

                        Text(
                            games.count == 1
                            ? first.name
                            : "\(games.count) saved games"
                        )
                        .font(.subheadline)
                        .foregroundStyle(PT.textSecondary)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .foregroundStyle(PT.textSecondary)
                }
                .padding(16)
                .ptCard()
            }
            .buttonStyle(.plain)
        }
    }

    private var favoriteGames: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Favorite games")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(PT.text)

            if libraryError != nil {
                Text("Couldn’t load favorite games.")
                    .foregroundStyle(PT.textSecondary)

            } else if let libraryGames {
                let favorites = libraryGames.filter(\.isLibraryFavorite)

                if favorites.isEmpty {
                    Text("Tap the heart on a game in your library. When it fills in, the game will appear here.")
                        .foregroundStyle(PT.textSecondary)

                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(favorites) { game in
                                NavigationLink {
                                    DiscoverView(
                                        favoritesOnly: true,
                                        gameName: game.name
                                    )
                                } label: {
                                    VStack(spacing: 6) {
                                        Text(game.initials)
                                            .font(.headline)

                                        Text(game.name)
                                            .font(.caption)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.center)
                                    }
                                    .foregroundStyle(.white)
                                    .frame(width: 92, height: 76)
                                    .background(
                                        LinearGradient(
                                            colors: game.colors,
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ),
                                        in: RoundedRectangle(
                                            cornerRadius: 16
                                        )
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(game.name)
                            }
                        }
                    }
                }

            } else {
                ProgressView("Loading favorites…")
            }

            NavigationLink("Open Game Library") {
                DiscoverView()
            }
            .font(.subheadline.weight(.semibold))
        }
    }
}

// MARK: - Edit Profile

struct EditProfileView: View {
    @Binding var profile: UserProfileModel

    @State private var draft: UserProfileModel
    @State private var avatarItem: PhotosPickerItem?
    @State private var avatarPreview: UIImage?
    @State private var isLoadingAvatar = false
    @State private var avatarError: String?
    @State private var bannerItem: PhotosPickerItem?
    @State private var uploadedAvatarURL: String?
    @State private var uploadedBannerURL: String?
    @State private var isSaving = false
    @State private var saveError: String?

    @Environment(\.dismiss) private var dismiss

    init(profile: Binding<UserProfileModel>) {
        _profile = profile
        _draft = State(initialValue: profile.wrappedValue)
    }

    var body: some View {
        ZStack {
            PTBackground()

            VStack(spacing: 0) {
                PTHeader(
                    caption: "Customize your card",
                    title: "Edit profile"
                ) {
                    if !isSaving {
                        dismiss()
                    }
                }

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        banner
                        photo

                        VStack(spacing: 18) {
                            PTField(
                                label: "Display name",
                                text: $draft.displayName
                            )

                            PTField(
                                label: "Gamertag",
                                text: $draft.gamertag
                            )

                            bioField

                            PTField(
                                label: "Location",
                                text: $draft.location
                            )

                            privateRow

                            Picker(
                                "Card theme",
                                selection: $draft.theme
                            ) {
                                ForEach(ProfileTheme.allCases) { theme in
                                    Text(theme.rawValue).tag(theme)
                                }
                            }
                            .tint(draft.theme.tint)

                            if !draft.badges.isEmpty {
                                VStack(
                                    alignment: .leading,
                                    spacing: 10
                                ) {
                                    Text("Showcase badges")
                                        .foregroundStyle(PT.textSecondary)

                                    ForEach(
                                        draft.badges,
                                        id: \.self
                                    ) { badge in
                                        Toggle(
                                            badge,
                                            isOn: Binding(
                                                get: {
                                                    draft.showcaseBadges.contains(badge)
                                                },
                                                set: { selected in
                                                    if selected {
                                                        draft.showcaseBadges.append(badge)
                                                    } else {
                                                        draft.showcaseBadges.removeAll {
                                                            $0 == badge
                                                        }
                                                    }
                                                }
                                            )
                                        )
                                        .tint(draft.theme.tint)
                                    }
                                }
                            }

                            if let saveError {
                                Text(saveError)
                                    .foregroundStyle(PT.danger)
                                    .accessibilityAddTraits(.updatesFrequently)
                            }

                            PTPrimaryButton(
                                title: isSaving
                                ? "Saving…"
                                : "Save changes"
                            ) {
                                Task { await save() }
                            }
                            .padding(.top, 4)
                            .disabled(
                                isLoadingAvatar || avatarError != nil
                            )
                        }
                        .padding(.top, 24)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 40)
                }
                .disabled(isSaving)
            }
        }
        .task(id: avatarItem) {
            await loadAvatarPreview(for: avatarItem)
        }
        .onChange(of: bannerItem) { _, _ in
            uploadedBannerURL = nil
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
    }

    // MARK: Banner

    private var banner: some View {
        ZStack(alignment: .bottomTrailing) {
            ProfilePhoto(
                url: uploadedBannerURL ?? draft.bannerURL
            ) {
                PTBanner(showLines: false)
            }

            PhotosPicker(
                selection: $bannerItem,
                matching: .images
            ) {
                HStack(spacing: 6) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 12, weight: .semibold))

                    Text(
                        bannerItem == nil
                        ? "Change banner"
                        : "Banner selected"
                    )
                    .font(.system(size: 11, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.black.opacity(0.65))
                )
            }
            .padding(12)
        }
        .frame(height: 138)
        .clipShape(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
    }

    // MARK: Profile Photo

    private var photo: some View {
        VStack(spacing: 10) {
            Group {
                if let avatarPreview {
                    Image(uiImage: avatarPreview)
                        .resizable()
                        .scaledToFill()
                } else {
                    ProfilePhoto(url: draft.avatarURL) {
                        PTAvatar(size: 88)
                    }
                }
            }
            .frame(width: 88, height: 88)
            .clipShape(Circle())
            .accessibilityHidden(true)

            PhotosPicker(
                selection: $avatarItem,
                matching: .images
            ) {
                Label(
                    draft.avatarURL == nil && avatarPreview == nil
                    ? "Add profile photo"
                    : "Change profile photo",
                    systemImage: "camera"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PT.text)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(
                    draft.theme.tint.opacity(0.22),
                    in: Capsule()
                )
                .overlay {
                    Capsule().strokeBorder(
                        draft.theme.tint.opacity(0.60)
                    )
                }
            }
            .buttonStyle(.plain)

            if isLoadingAvatar {
                ProgressView("Loading photo…")
                    .font(.footnote)

            } else if let avatarError {
                Text(avatarError)
                    .font(.footnote)
                    .foregroundStyle(PT.danger)
            }
        }
        .padding(.top, 18)
    }

    // MARK: Load Avatar Preview

    private func loadAvatarPreview(
        for item: PhotosPickerItem?
    ) async {
        uploadedAvatarURL = nil
        avatarPreview = nil
        avatarError = nil
        isLoadingAvatar = item != nil

        guard let item else {
            return
        }

        do {
            let data = try await item.loadTransferable(type: Data.self)

            guard !Task.isCancelled,
                  avatarItem == item else {
                return
            }

            guard let data,
                  let image = UIImage(data: data) else {
                throw CocoaError(.fileReadCorruptFile)
            }

            avatarPreview = image

        } catch {
            guard !Task.isCancelled,
                  avatarItem == item else {
                return
            }

            avatarError = "Couldn’t read this photo. Choose another one."
        }

        isLoadingAvatar = false
    }

    // MARK: Save Profile

    private func save() async {
        guard !isSaving,
              !isLoadingAvatar,
              avatarError == nil else {
            return
        }

        let name = draft.displayName.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !name.isEmpty else {
            saveError = "Enter a display name."
            return
        }

        isSaving = true
        saveError = nil

        defer {
            isSaving = false
        }

        do {
            if let avatarItem,
               uploadedAvatarURL == nil {
                uploadedAvatarURL = try await upload(avatarItem)
            }

            if let bannerItem,
               uploadedBannerURL == nil {
                uploadedBannerURL = try await upload(bannerItem)
            }

            draft.displayName = name

            try await ProfileAndTournamentService.shared.saveProfile(
                draft,
                avatarURL: uploadedAvatarURL,
                bannerURL: uploadedBannerURL
            )

            draft.avatarURL = uploadedAvatarURL ?? draft.avatarURL
            draft.bannerURL = uploadedBannerURL ?? draft.bannerURL

            profile = draft
            dismiss()

        } catch {
            saveError = error.localizedDescription
        }
    }

    private func upload(
        _ item: PhotosPickerItem
    ) async throws -> String {
        guard let data = try await item.loadTransferable(
            type: Data.self
        ) else {
            throw CocoaError(.fileReadCorruptFile)
        }

        return try await CloudinaryService.shared.uploadProfileImage(data)
    }

    // MARK: Bio

    private var bioField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Bio")
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.5)
                .foregroundColor(PT.textSecondary)

            ZStack(alignment: .bottomTrailing) {
                TextEditor(text: $draft.bio)
                    .scrollContentBackground(.hidden)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(PT.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(height: 92)
                    .background(
                        RoundedRectangle(
                            cornerRadius: 16,
                            style: .continuous
                        )
                        .fill(PT.field)
                    )
                    .overlay(
                        RoundedRectangle(
                            cornerRadius: 16,
                            style: .continuous
                        )
                        .stroke(PT.stroke, lineWidth: 1)
                    )
                    .onChange(of: draft.bio) { _, newValue in
                        if newValue.count > 120 {
                            draft.bio = String(newValue.prefix(120))
                        }
                    }

                Text("\(draft.bio.count)/120")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(PT.textSecondary)
                    .padding(12)
            }
        }
    }

    // MARK: Private Profile

    private var privateRow: some View {
        HStack(spacing: 12) {
            PTIconTile(
                systemName: "person.2",
                tint: Color(
                    red: 0.55,
                    green: 0.50,
                    blue: 0.98
                )
            )

            VStack(alignment: .leading, spacing: 3) {
                Text("Private profile")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(PT.text)

                Text("Profile visibility preference")
                    .font(.system(size: 10))
                    .foregroundColor(PT.textSecondary)
            }

            Spacer()

            Toggle("", isOn: $draft.isPrivate)
                .labelsHidden()
                .tint(PT.accent)
        }
        .padding(12)
        .ptCard(radius: 18)
    }
}

// MARK: - Profile Photo

struct ProfilePhoto<Placeholder: View>: View {
    let url: String?

    @ViewBuilder let placeholder: () -> Placeholder

    var body: some View {
        if let url,
           let imageURL = URL(string: url) {
            Color.clear
                .overlay {
                    AsyncImage(url: imageURL) { phase in
                        if let image = phase.image {
                            image
                                .resizable()
                                .scaledToFill()
                        } else {
                            placeholder()
                        }
                    }
                }
                .clipped()
        } else {
            placeholder()
        }
    }
}

// MARK: - Profile Theme Tint

private extension ProfileTheme {
    var tint: Color {
        switch self {
        case .obsidian:
            PT.accent
        case .violet:
            .purple
        case .aqua:
            .mint
        }
    }
}

// MARK: - Labeled Text Field

struct PTField: View {
    let label: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.5)
                .foregroundColor(PT.textSecondary)

            TextField("", text: $text)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(PT.text)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(
                    RoundedRectangle(
                        cornerRadius: 16,
                        style: .continuous
                    )
                    .fill(PT.field)
                )
                .overlay(
                    RoundedRectangle(
                        cornerRadius: 16,
                        style: .continuous
                    )
                    .stroke(PT.stroke, lineWidth: 1)
                )
        }
    }
}
