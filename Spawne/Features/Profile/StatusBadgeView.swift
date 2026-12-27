//
//  StatusBadgeView.swift
//  Spawne
//
//  Created by BP-36-201-13 on 02/12/2026.
//

import SwiftUI
import FirebaseFirestore
import FirebaseAuth

// MARK: Activity status options

enum PlayerActivityStatus: String, CaseIterable, Sendable {

    case online = "Online"
    case inGame = "In-Game"
    case away = "Away"
    case offline = "Offline"

    var color: Color {
        switch self {
        case .online:
            return PT.adaptive(Color(spawneHex: "00F5D4"), light: PT.success)
        case .inGame:
            return PT.adaptive(.blue, light: PT.verified)
        case .away:
            return PT.adaptive(.yellow, light: PT.gold)
        case .offline:
            return PT.textSecondary
        }
    }

    var icon: String {
        switch self {
        case .online:
            return "checkmark.circle"
        case .inGame:
            return "gamecontroller"
        case .away:
            return "clock"
        case .offline:
            return "moon"
        }
    }

    var description: String {
        switch self {
        case .online:
            return "Available to play"
        case .inGame:
            return "Currently playing"
        case .away:
            return "Temporarily unavailable"
        case .offline:
            return "Appear offline"
        }
    }
}

// Shared presence is separate from the public player directory.
enum ActivityVisibility: String, CaseIterable, Sendable {
    case everyone = "Everyone"
    case friends = "Friends only"
    case nobody = "Nobody"
}

struct PlayerPresence: Sendable {
    let status: PlayerActivityStatus
    let message: String
    let visibility: ActivityVisibility
    let expiresAt: Date?

    nonisolated init(profile: [String: Any]) {
        status = (profile["status"] as? String).flatMap(PlayerActivityStatus.init(rawValue:)) ?? .online
        message = profile["statusMessage"] as? String ?? ""
        visibility = (profile["statusVisibility"] as? String).flatMap(ActivityVisibility.init(rawValue:)) ?? .everyone
        expiresAt = (profile["statusExpiresAt"] as? Timestamp)?.dateValue()
    }

    nonisolated var effectiveStatus: PlayerActivityStatus {
        if let expiresAt, expiresAt <= Date() { return .offline }
        return status
    }

    nonisolated var effectiveMessage: String {
        if let expiresAt, expiresAt <= Date() { return "" }
        return message
    }

    nonisolated func publicCardStatus(isPrivate: Bool) -> String {
        guard !isPrivate, visibility == .everyone, expiresAt == nil else { return "" }
        return status.rawValue
    }

    @MainActor
    static func updates(for uid: String) -> AsyncStream<PlayerPresence?> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { stream in
            guard let viewer = Auth.auth().currentUser?.uid else {
                stream.finish()
                return
            }
            let listener = Firestore.firestore().collection("playerPresence").document(uid)
                .addSnapshotListener(includeMetadataChanges: true) { snapshot, error in
                    guard Auth.auth().currentUser?.uid == viewer else {
                        stream.finish()
                        return
                    }
                    guard error == nil, let snapshot, !snapshot.metadata.isFromCache,
                          !snapshot.metadata.hasPendingWrites,
                          let fields = snapshot.data(), fields["status"] is String else {
                        stream.yield(nil)
                        return
                    }
                    stream.yield(PlayerPresence(profile: fields))
                }
            stream.onTermination = { _ in listener.remove() }
        }
    }
}

struct SharedActivityLabel: View {
    let userID: String
    let legacyActivity: String
    @State private var presence: PlayerPresence?

    var body: some View {
        TimelineView(.explicit([.now, presence?.expiresAt ?? .distantFuture].sorted())) { context in
            if let presence, presence.expiresAt.map({ $0 > context.date }) ?? true {
                let text = [presence.status.rawValue, presence.message].filter { !$0.isEmpty }.joined(separator: " · ")
                Text(text).foregroundStyle(presence.status.color).lineLimit(2)
            } else if !legacyActivity.isEmpty {
                Text(legacyActivity).foregroundStyle(PT.textSecondary).lineLimit(1)
            }
        }
        .font(.footnote)
        .task(id: userID) {
            presence = nil
            for await update in PlayerPresence.updates(for: userID) {
                presence = update
            }
            presence = nil
        }
    }
}

// MARK: Reusable activity status badge

struct StatusBadgeView: View {

    var status: PlayerActivityStatus = .online

    var body: some View {
        HStack(spacing: 6) {

            Circle()
                .fill(status.color)
                .frame(width: 9, height: 9)

            Text(status.rawValue)
                .font(.caption)
                .fontWeight(.medium)
                .foregroundColor(status.color)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(status.color.opacity(0.1))
        .clipShape(Capsule())
        .accessibilityLabel("Status: \(status.rawValue)")
    }
}

// MARK: Activity status selection screen

struct ActivityStatusView: View {

    @Binding var selectedStatus: PlayerActivityStatus
    @Binding var statusExpiresAt: Date?

    @State private var draftStatus: PlayerActivityStatus = .online
    @State private var message = ""
    @State private var visibility: ActivityVisibility = .everyone
    @State private var durationMinutes = 0
    @State private var savedMessage = ""
    @State private var hasEdits = false
    private let durations = [0, 30, 60, 240]


    @State private var profile = UserProfileModel()

    // Firebase state

    @State private var listener: ListenerRegistration?
    @State private var userId: String?
    @State private var isLoading = true
    @State private var isSaving = false
    @State private var errorMessage = ""
    @State private var sharingNotice: String?

    private var background: Color { PT.bg }
    private var cardColor: Color { PT.card }
    private var violet: Color { PT.accent }
    private var mint: Color { PT.highlight }

    var body: some View {

        ScrollView {

            VStack(alignment: .leading, spacing: 24) {

                // Page heading

                VStack(alignment: .leading, spacing: 5) {

                    Text("PLAYER ACTIVITY")
                        .font(.caption)
                        .tracking(2)
                        .foregroundColor(PT.textSecondary)

                    Text("Activity Status")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                }

                // Current player profile

                profileCard

                // Firebase loading and saving indicators

                if isLoading || isSaving {

                    HStack(spacing: 10) {

                        ProgressView()
                            .tint(mint)

                        Text(isLoading
                             ? "Loading status..."
                             : "Saving status...")
                            .font(.caption)
                            .foregroundColor(PT.textSecondary)
                    }
                }

                // Firebase error message

                if !errorMessage.isEmpty {

                    Text(errorMessage)
                        .font(.caption)
                        .foregroundColor(.red)
                }

                // Status selection heading

                VStack(alignment: .leading, spacing: 6) {

                    Text("Set your status")
                        .font(.title2)
                        .fontWeight(.bold)

                    Text("Choose a status and tap Save status below.")
                        .font(.subheadline)
                        .foregroundColor(PT.textSecondary)
                }

                // Available status options

                VStack(spacing: 12) {

                    ForEach(
                        PlayerActivityStatus.allCases,
                        id: \.self
                    ) { status in

                        statusRow(status: status)
                    }
                }
                .disabled(isLoading || isSaving || userId == nil)

                statusSettings

                // Information card

                HStack(alignment: .top, spacing: 12) {

                    Image(systemName: "info.circle")
                        .foregroundColor(mint)

                    VStack(alignment: .leading, spacing: 8) {

                        Text("Your status is manually selected. Game activity is not automatically detected.")
                            .font(.caption)
                            .foregroundColor(PT.textSecondary)

                        Text("Your saved visibility controls who can see your activity and message in Friends and Chat. A shared player card is required.")
                            .font(.caption)
                            .foregroundColor(PT.textSecondary)
                    }

                    Spacer()
                }
                .padding()
                .background(cardColor)
                .cornerRadius(14)
            }
            .padding(20)
        }
        .foregroundColor(PT.text)
        .background(background.ignoresSafeArea())

        // Load status and registered player profile

        .task {
            await loadStatus()
            await loadPlayerProfile()
        }

        .task {
            while !Task.isCancelled {
                if let expires = statusExpiresAt, expires <= Date() {
                    selectedStatus = .offline
                    savedMessage = ""
                    statusExpiresAt = nil
                    if !hasEdits { draftStatus = .offline; message = ""; durationMinutes = 0 }
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }

        // Remove listener when leaving the screen

        .onDisappear {
            listener?.remove()
            listener = nil
        }
    }

    private var statusSettings: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("Status settings").font(.title2.bold())
            if let sharingNotice {
                Text(sharingNotice).font(.footnote).foregroundStyle(PT.textSecondary)
            }
            Text("Custom message").font(.subheadline.bold())
            TextField("e.g. Looking for a squad", text: Binding(
                get: { message },
                set: { message = String($0.prefix(60)); hasEdits = true }
            ))
            .padding(12)
            .background(cardColor)
            .cornerRadius(12)
            Text("\(message.count)/60").font(.caption).foregroundColor(PT.textSecondary)

            Text("Who can see your activity?").font(.subheadline.bold())
            Picker("Visibility", selection: Binding(
                get: { visibility },
                set: { visibility = $0; hasEdits = true }
            )) {
                ForEach(ActivityVisibility.allCases, id: \.self) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .pickerStyle(.segmented)

            if profile.isPrivate {
                Text("Your private profile overrides this setting. Other players cannot see your activity.")
                    .font(.caption).foregroundColor(PT.gold)
            }

            Text("Duration").font(.subheadline.bold())
            Picker("Duration", selection: Binding(
                get: { durationMinutes },
                set: { durationMinutes = $0; hasEdits = true }
            )) {
                ForEach(durations, id: \.self) { minutes in
                    Text(durationLabel(minutes)).tag(minutes)
                }
            }
            .pickerStyle(.menu)
            .tint(mint)
            Text("Timed statuses return to Offline when the duration ends. Saving starts the selected duration again.")
                .font(.caption).foregroundColor(PT.textSecondary)

            Button {
                Task { await saveStatus(draftStatus) }
            } label: {
                Text("Save status")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .foregroundStyle(.white)
                    .background(violet)
                    .cornerRadius(14)
            }
            .buttonStyle(.plain)
        }
        .disabled(isLoading || isSaving || userId == nil)
    }

    // MARK: Load registered player profile

    @MainActor
    private func loadPlayerProfile() async {

        do {

            profile = try await ProfileAndTournamentService.shared
                .loadProfile()

        } catch {

            print("Unable to load player profile: \(error.localizedDescription)")
        }
    }

    // MARK: Firebase - Load saved status

    @MainActor
    private func loadStatus() async {

        listener?.remove()
        listener = nil

        isLoading = true
        errorMessage = ""
        userId = nil

        defer {
            isLoading = false
        }

        do {

            let uid = try await AuthService.shared
                .signInIfNeeded()

            let reference = Firestore.firestore()
                .collection("users")
                .document(uid)

            let document = try await reference.getDocument()

            applySaved(document.data() ?? [:])

            guard !Task.isCancelled else {
                return
            }

            userId = uid

            startStatusListener(userId: uid)

            print("Activity status loaded successfully")

        } catch {

            errorMessage = "Unable to load status: \(error.localizedDescription)"
        }
    }

    // MARK: Firebase - Save selected status

    @MainActor
    private func saveStatus(
        _ status: PlayerActivityStatus
    ) async {

        guard let uid = userId,
              Auth.auth().currentUser?.uid == uid,
              !isSaving else {

            return
        }

        isSaving = true
        errorMessage = ""

        defer {
            isSaving = false
        }

        do {

            let shared = try await ProfileAndTournamentService.shared
                .saveActivityStatus(
                    status,
                    message: message,
                    visibility: visibility,
                    durationMinutes: durationMinutes
                )

            guard Auth.auth().currentUser?.uid == uid else { return }
            hasEdits = false
            let updated = try await Firestore.firestore().collection("users").document(uid)
                .getDocument(source: .server)
            applySaved(updated.data() ?? [:])
            sharingNotice = shared ? nil : "Saved to your account. Sharing is currently unavailable for this status."

        } catch {

            errorMessage = "Unable to save status: \(error.localizedDescription)"
        }
    }

    // MARK: Firebase - Real-time status listener

    @MainActor
    private func startStatusListener(userId: String) {

        listener?.remove()

        listener = Firestore.firestore()
            .collection("users")
            .document(userId)
            .addSnapshotListener { snapshot, error in

                if let error = error {

                    let message = error.localizedDescription

                    Task { @MainActor in
                        errorMessage = message
                    }

                    return
                }

                guard let snapshot, !snapshot.metadata.hasPendingWrites,
                      let data = snapshot.data() else { return }
                Task { @MainActor in
                    guard Auth.auth().currentUser?.uid == userId else { return }
                    applySaved(data)
                }
            }
    }

    private func applySaved(_ data: [String: Any]) {
        let presence = PlayerPresence(profile: data)
        selectedStatus = presence.effectiveStatus
        savedMessage = presence.effectiveMessage
        statusExpiresAt = presence.expiresAt.flatMap { $0 > Date() ? $0 : nil }
        if !hasEdits {
            draftStatus = presence.effectiveStatus
            message = presence.effectiveMessage
            visibility = presence.visibility
            let saved = data["statusDurationMinutes"] as? Int ?? 0
            durationMinutes = statusExpiresAt == nil ? 0 : (durations.contains(saved) ? saved : 0)
        }
    }

    private func durationLabel(_ minutes: Int) -> String {
        switch minutes {
        case 30: return "30 minutes"
        case 60: return "1 hour"
        case 240: return "4 hours"
        default: return "Until I change it"
        }
    }

    // MARK: Player profile card

    var profileCard: some View {

        HStack(spacing: 16) {

            ZStack(alignment: .bottomTrailing) {

                // Registered user's profile picture

                AsyncImage(
                    url: URL(string: profile.avatarURL ?? "")
                ) { phase in

                    if let image = phase.image {

                        image
                            .resizable()
                            .scaledToFill()

                    } else {

                        Circle()
                            .fill(Color.gray.opacity(0.2))
                            .overlay {

                                Image(systemName: "person.fill")
                                    .font(.system(size: 30))
                                    .foregroundColor(PT.textSecondary)
                            }
                    }
                }
                .frame(width: 76, height: 76)
                .clipShape(Circle())

                if !isLoading && userId != nil {

                    Circle()
                        .fill(selectedStatus.color)
                        .frame(width: 17, height: 17)
                        .overlay {

                            Circle()
                                .stroke(cardColor, lineWidth: 3)
                        }
                }
            }

            VStack(alignment: .leading, spacing: 7) {

                Text(profile.displayName.isEmpty
                     ? "Player"
                     : profile.displayName)
                    .font(.title2)
                    .fontWeight(.bold)

                Text(
                    [profile.gamertag, profile.location]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                )
                .font(.caption)
                .foregroundColor(PT.textSecondary)

                if isLoading {

                    Text("Loading status...")
                        .font(.caption)
                        .foregroundColor(PT.textSecondary)

                } else if userId != nil {

                    StatusBadgeView(status: selectedStatus)
                    if !savedMessage.isEmpty {
                        Text(savedMessage).font(.caption).foregroundColor(PT.text)
                    }
                    if let expiresAt = statusExpiresAt {
                        Text("Ends " + expiresAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption2).foregroundColor(PT.textSecondary)
                    }

                } else {

                    Text("Status unavailable")
                        .font(.caption)
                        .foregroundColor(PT.textSecondary)
                }
            }

            Spacer()
        }
        .padding(20)
        .background(cardColor)
        .cornerRadius(18)
    }

    // MARK: Reusable status selection row

    func statusRow(
        status: PlayerActivityStatus
    ) -> some View {

        Button {

            draftStatus = status
            hasEdits = true

        } label: {

            HStack(spacing: 14) {

                Image(systemName: status.icon)
                    .font(.system(size: 21))
                    .foregroundColor(status.color)
                    .frame(width: 46, height: 46)
                    .background(status.color.opacity(0.1))
                    .cornerRadius(12)

                VStack(alignment: .leading, spacing: 5) {

                    Text(status.rawValue)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundColor(PT.text)

                    Text(status.description)
                        .font(.caption)
                        .foregroundColor(PT.textSecondary)
                }

                Spacer()

                Image(
                    systemName: !isLoading && userId != nil && draftStatus == status
                    ? "checkmark.circle.fill"
                    : "circle"
                )
                .font(.title3)
                .foregroundColor(
                    !isLoading && userId != nil && draftStatus == status
                    ? mint : .gray
                )
            }
            .padding(14)
            .background(cardColor)
            .cornerRadius(16)
            .overlay {

                RoundedRectangle(cornerRadius: 16)
                    .stroke(
                        !isLoading && userId != nil && draftStatus == status
                        ? violet
                        : PT.stroke,
                        lineWidth: 1
                    )
            }
        }
        .buttonStyle(.plain)
    }
}
