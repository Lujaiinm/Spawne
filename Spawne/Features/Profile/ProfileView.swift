import SwiftUI
import FirebaseFirestore
import FirebaseAuth

struct ProfileData {
    var displayName = "Nova"
    var gamertag = "@novaa"
    var bio = ""
    var location = "Bahrain"
    var isPrivate = false
}

// MARK: - Profile

struct ProfileView: View {
    @State private var profile = ProfileData()
    @State private var showEdit = false
    @State private var activityStatus: PlayerActivityStatus = .online

    // Screen-Time Guardian
    @State private var dailyLimit = 3.0
    @State private var guardianEnabled = true
    @State private var guardianSettingsLoaded = false
    @State private var isSavingGuardian = false
    @State private var guardianError: String?
    @State private var guardianSaveTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ZStack {
                PTBackground()

                VStack(spacing: 0) {
                    PTHeader(caption: "Player card", title: "Profile")

                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 28) {
                            playerCard
                            playerOverview
                            screenTimeGuardian
                            favoriteGames
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
                        .padding(.bottom, 110)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showEdit) {
                EditProfileView(profile: $profile)
            }
            .task {
                await loadProfileSettings()
            }
            .onChange(of: dailyLimit) { _, _ in
                scheduleGuardianSave()
            }
            .onChange(of: guardianEnabled) { _, _ in
                scheduleGuardianSave()
            }
            .onDisappear {
                guardianSaveTask?.cancel()
            }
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

            if let savedStatus = data["status"] as? String,
               let status = PlayerActivityStatus(rawValue: savedStatus) {
                activityStatus = status
            }

            if let savedLimit = data["dailyScreenTimeLimit"] as? Double {
                dailyLimit = min(max(savedLimit, 1), 8)
            }

            if let savedGuardian = data["guardianEnabled"] as? Bool {
                guardianEnabled = savedGuardian
            }

            guardianSettingsLoaded = true

        } catch {
            guardianSettingsLoaded = true
            guardianError = "Couldn't load your settings."
            print("Error loading profile settings: \(error.localizedDescription)")
        }
    }

    // MARK: - Schedule Save

    private func scheduleGuardianSave() {
        guard guardianSettingsLoaded else { return }

        guardianSaveTask?.cancel()

        guardianSaveTask = Task {
            try? await Task.sleep(for: .milliseconds(500))

            guard !Task.isCancelled else { return }

            await saveGuardianSettings()
        }
    }

    // MARK: - Save Screen-Time Settings

    @MainActor
    private func saveGuardianSettings() async {
        guard guardianSettingsLoaded else { return }

        isSavingGuardian = true
        guardianError = nil

        do {
            let uid = try await AuthService.shared.signInIfNeeded()

            try await Firestore.firestore()
                .collection("users")
                .document(uid)
                .setData([
                    "dailyScreenTimeLimit": dailyLimit,
                    "guardianEnabled": guardianEnabled
                ], merge: true)

            isSavingGuardian = false

        } catch {
            isSavingGuardian = false
            guardianError = "Couldn't save your settings. Please try again."
            print("Error saving Screen-Time settings: \(error.localizedDescription)")
        }
    }

    // MARK: Player card

    private var playerCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            PTBanner()
                .frame(height: 120)

            HStack(alignment: .top) {
                PTAvatar(size: 88, showPlus: true)
                    .offset(y: -44)

                Spacer()

                Button {
                    showEdit = true
                } label: {
                    Text("Edit profile")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .frame(height: 38)
                        .background(Capsule().fill(Color.white.opacity(0.06)))
                        .overlay(Capsule().stroke(PT.stroke, lineWidth: 1))
                }
                .padding(.top, 6)
            }
            .padding(.horizontal, 16)
            .frame(height: 44)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(profile.displayName)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(.white)

                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(PT.verified)
                }

                Text(profile.location.isEmpty
                     ? profile.gamertag
                     : "\(profile.gamertag) · \(profile.location)")
                    .font(.system(size: 15))
                    .foregroundColor(PT.textSecondary)

                StatusBadgeView(status: activityStatus)
                    .padding(.top, 2)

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
                    .padding(.top, 4)
                } else {
                    Text(profile.bio)
                        .font(.system(size: 14))
                        .foregroundColor(.white.opacity(0.85))
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)

            statsRow
                .padding(16)
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .ptCard(radius: 28)
    }

    private var statsRow: some View {
        HStack(spacing: 0) {
            statCell("3", "Friends")
            Rectangle().fill(PT.stroke).frame(width: 1)
            statCell("5", "Followers")
            Rectangle().fill(PT.stroke).frame(width: 1)
            statCell("3", "Following")
        }
        .frame(height: 58)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(PT.stroke, lineWidth: 1)
        )
    }

    private func statCell(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.white)

            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(PT.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Player overview

    private var playerOverview: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Player overview")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)

            VStack(spacing: 0) {
                NavigationLink {
                    DiscoverView()
                } label: {
                    overviewRow(
                        "books.vertical",
                        Color(red: 0.55, green: 0.50, blue: 0.98),
                        "Game library",
                        "4 connected games"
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
                        "2 unclaimed items"
                    )
                }
                .buttonStyle(.plain)

                divider

                NavigationLink {
                    ActivityStatusView(selectedStatus: $activityStatus)
                } label: {
                    overviewRow(
                        "circle.lefthalf.filled",
                        Color(red: 0, green: 245/255, blue: 212/255),
                        "Activity status",
                        activityStatus.rawValue
                    )
                }
                .buttonStyle(.plain)

                divider

                overviewRow(
                    "checkmark.shield",
                    Color(red: 0.55, green: 0.75, blue: 0.95),
                    "Screen-Time Guardian",
                    "Manage your daily gaming limit below"
                )

                divider

                overviewRow(
                    "gearshape",
                    Color(red: 0.30, green: 0.80, blue: 0.90),
                    "Host & Admin tools",
                    "Tournaments, announcements, and moderation"
                )
            }
            .ptCard(radius: 20)
        }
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
            PTIconTile(systemName: icon, tint: tint)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)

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

    // MARK: Screen-Time Guardian

    private var screenTimeGuardian: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "clock.fill")
                    .foregroundColor(PT.accent)

                Text("Screen-Time Guardian")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.white)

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

            HStack {
                Text("Daily Screen-Time Limit")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white)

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

            Toggle(isOn: $guardianEnabled) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Enable Guardian")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)

                    Text("Enable your screen-time settings.")
                        .font(.system(size: 11))
                        .foregroundColor(PT.textSecondary)
                }
            }
            .tint(PT.accent)
            .disabled(!guardianSettingsLoaded)

            if let guardianError {
                HStack(spacing: 7) {
                    Image(systemName: "exclamationmark.circle.fill")

                    Text(guardianError)
                        .font(.system(size: 11))
                }
                .foregroundColor(.red)
            }

            HStack(spacing: 8) {
                Image(systemName: "info.circle.fill")
                    .foregroundColor(PT.accent)

                Text("Your preferences are saved to your account. Actual device usage tracking requires Apple's Screen Time permissions.")
                    .font(.system(size: 11))
                    .foregroundColor(PT.textSecondary)
            }
        }
        .padding(16)
        .ptCard(radius: 20)
    }

    // MARK: Favorite games

    private var favoriteGames: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Favorite games")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)

            HStack(spacing: 12) {
                Text("RL")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 54, height: 66)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.16, green: 0.32, blue: 0.85),
                                        Color(red: 0.11, green: 0.20, blue: 0.58)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )

                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundColor(.white.opacity(0.8))
                    .frame(width: 54, height: 66)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(
                                Color.white.opacity(0.25),
                                style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                            )
                    )
            }
        }
    }
}

// MARK: - Edit profile

struct EditProfileView: View {
    @Binding var profile: ProfileData
    @State private var draft: ProfileData
    @Environment(\.dismiss) private var dismiss

    init(profile: Binding<ProfileData>) {
        _profile = profile
        _draft = State(initialValue: profile.wrappedValue)
    }

    var body: some View {
        ZStack {
            PTBackground()

            VStack(spacing: 0) {
                PTHeader(caption: "Customize your card", title: "Edit profile") {
                    dismiss()
                }

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        banner
                        photo

                        VStack(spacing: 18) {
                            PTField(label: "Display name", text: $draft.displayName)
                            PTField(label: "Gamertag", text: $draft.gamertag)
                            bioField
                            PTField(label: "Location", text: $draft.location)
                            privateRow

                            PTPrimaryButton(title: "Save changes") {
                                profile = draft
                                dismiss()
                            }
                            .padding(.top, 4)
                        }
                        .padding(.top, 34)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 40)
                }
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
    }

    private var banner: some View {
        ZStack(alignment: .bottomTrailing) {
            PTBanner(showLines: false)

            Button { } label: {
                HStack(spacing: 6) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 12, weight: .semibold))

                    Text("Change banner")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.black.opacity(0.65))
                )
            }
            .padding(12)
        }
        .frame(height: 138)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var photo: some View {
        VStack(spacing: 10) {
            PTAvatar(size: 88)

            Button { } label: {
                HStack(spacing: 6) {
                    Image(systemName: "photo")
                        .font(.system(size: 12, weight: .semibold))

                    Text("Change photo")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundColor(PT.accent)
            }
        }
        .padding(.top, 18)
    }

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
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(height: 92)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(PT.field)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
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

    private var privateRow: some View {
        HStack(spacing: 12) {
            PTIconTile(
                systemName: "person.2",
                tint: Color(red: 0.55, green: 0.50, blue: 0.98)
            )

            VStack(alignment: .leading, spacing: 3) {
                Text("Private profile")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)

                Text(draft.isPrivate
                     ? "Only approved followers can view your profile."
                     : "Anyone can view your profile and public posts.")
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

// MARK: - Labeled text field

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
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(PT.field)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(PT.stroke, lineWidth: 1)
                )
        }
    }
}
