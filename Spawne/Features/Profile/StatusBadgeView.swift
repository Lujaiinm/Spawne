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

enum PlayerActivityStatus: String, CaseIterable {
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

    // Firebase state

    @State private var listener: ListenerRegistration?
    @State private var userId: String?
    @State private var isLoading = true
    @State private var isSaving = false
    @State private var errorMessage = ""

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

                    Text("Choose how you appear to other players.")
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

                // Information card

                HStack(alignment: .top, spacing: 12) {

                    Image(systemName: "info.circle")
                        .foregroundColor(mint)

                    Text("People who can find your shared player card can see this status in chat.")
                        .font(.caption)
                        .foregroundColor(PT.textSecondary)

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

        // Load status when the screen opens

        .task {
            await loadStatus()
        }

        // Remove listener when leaving the screen

        .onDisappear {
            listener?.remove()
            listener = nil
        }
    }

    // MARK: Firebase - Load saved status

    @MainActor
    private func loadStatus() async {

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

            if let savedStatus = document.data()?["status"] as? String,
               let activityStatus = PlayerActivityStatus(
                    rawValue: savedStatus
               ) {

                selectedStatus = activityStatus

            } else {

                // Create initial status if none exists

                try await reference.setData([
                    "status": selectedStatus.rawValue,
                    "statusUpdatedAt": FieldValue.serverTimestamp()
                ], merge: true)
            }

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
            try await ProfileAndTournamentService.shared.synchronizeActivityStatus(status)

            withAnimation(.easeInOut(duration: 0.2)) {
                selectedStatus = status
            }

            print("Status saved: \(status.rawValue)")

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

                guard let snapshot = snapshot,
                      !snapshot.metadata.hasPendingWrites,
                      let data = snapshot.data(),
                      let savedStatus = data["status"] as? String,
                      let activityStatus = PlayerActivityStatus(
                        rawValue: savedStatus
                      ) else {
                    return
                }

                Task { @MainActor in
                    selectedStatus = activityStatus
                }
            }
    }

    // MARK: Player profile card

    var profileCard: some View {

        HStack(spacing: 16) {

            ZStack(alignment: .bottomTrailing) {

                Circle()
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 76, height: 76)
                    .overlay {
                        Image(systemName: "person.fill")
                            .font(.system(size: 30))
                            .foregroundColor(PT.textSecondary)
                    }

                Circle()
                    .fill(selectedStatus.color)
                    .frame(width: 17, height: 17)
                    .overlay {
                        Circle()
                            .stroke(cardColor, lineWidth: 3)
                    }
            }

            VStack(alignment: .leading, spacing: 7) {

                Text("Nova")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("@novaa · Bahrain")
                    .font(.caption)
                    .foregroundColor(PT.textSecondary)

                StatusBadgeView(status: selectedStatus)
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

            Task {
                await saveStatus(status)
            }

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
                    systemName: selectedStatus == status
                    ? "checkmark.circle.fill"
                    : "circle"
                )
                .font(.title3)
                .foregroundColor(
                    selectedStatus == status
                    ? mint : .gray
                )
            }
            .padding(14)
            .background(cardColor)
            .cornerRadius(16)
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(
                        selectedStatus == status
                        ? violet
                        : PT.text.opacity(0.05),
                        lineWidth: 1
                    )
            }
        }
        .buttonStyle(.plain)
    }
}
