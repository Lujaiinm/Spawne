//
//  StatusBadgeView.swift
//  Spawne
//
//  Created by BP-36-201-13 on 02/12/2026.
//

import SwiftUI

// MARK: Activity status options

enum PlayerActivityStatus: String, CaseIterable {
    case online = "Online"
    case inGame = "In-Game"
    case away = "Away"
    case offline = "Offline"

    var color: Color {
        switch self {
        case .online:
            return Color(red: 0, green: 245/255, blue: 212/255)
        case .inGame:
            return .blue
        case .away:
            return .yellow
        case .offline:
            return .gray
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

    let background = Color(
        red: 14/255,
        green: 14/255,
        blue: 20/255
    )

    let cardColor = Color(
        red: 26/255,
        green: 28/255,
        blue: 40/255
    )

    let violet = Color(
        red: 108/255,
        green: 43/255,
        blue: 217/255
    )

    let mint = Color(
        red: 0,
        green: 245/255,
        blue: 212/255
    )

    // Temporary selected status

    @State private var selectedStatus: PlayerActivityStatus = .online

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {

                // Page heading

                VStack(alignment: .leading, spacing: 5) {

                    Text("PLAYER ACTIVITY")
                        .font(.caption)
                        .tracking(2)
                        .foregroundColor(.gray)

                    Text("Activity Status")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                }

                // Current player profile

                profileCard

                // Status selection heading

                VStack(alignment: .leading, spacing: 6) {

                    Text("Set your status")
                        .font(.title2)
                        .fontWeight(.bold)

                    Text("Choose how you appear to other players.")
                        .font(.subheadline)
                        .foregroundColor(.gray)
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

                // Information card

                HStack(alignment: .top, spacing: 12) {

                    Image(systemName: "info.circle")
                        .foregroundColor(mint)

                    Text("Your activity status lets your friends know when you're available to play.")
                        .font(.caption)
                        .foregroundColor(.gray)

                    Spacer()
                }
                .padding()
                .background(cardColor)
                .cornerRadius(14)
            }
            .padding(20)
        }
        .foregroundColor(.white)
        .background(background.ignoresSafeArea())
        .preferredColorScheme(.dark)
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
                            .foregroundColor(.gray)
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
                    .foregroundColor(.gray)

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

            withAnimation(.easeInOut(duration: 0.2)) {
                selectedStatus = status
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
                        .foregroundColor(.white)

                    Text(status.description)
                        .font(.caption)
                        .foregroundColor(.gray)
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
                        : Color.white.opacity(0.05),
                        lineWidth: 1
                    )
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: Xcode preview

#Preview {
    ActivityStatusView()
}

