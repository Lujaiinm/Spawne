//
//  DailyPulseView.swift
//  Spawne
//
//  Created by Lujain Saleh on 29/11/2026.
//

import SwiftUI

struct DailyPulseView: View {
    @State private var checkedIn = false

    private let days = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    var body: some View {
        GamificationPage(title: "Daily Pulse", subtitle: "Check in and keep your streak going.") {
            VStack(alignment: .leading, spacing: 16) {
                Label("CURRENT STREAK", systemImage: "flame.fill")
                    .font(.caption.bold())
                    .foregroundStyle(GamificationStyle.mint)

                Text(checkedIn ? "4 days" : "3 days")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)

                Text(checkedIn ? "You're checked in for today." : "Check in today to reach 4 days.")
                    .foregroundStyle(.secondary)

                Button {
                    checkedIn = true
                } label: {
                    Label(checkedIn ? "Checked in" : "Check in", systemImage: checkedIn ? "checkmark.circle.fill" : "bolt.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .padding(.horizontal, 12)
                        .foregroundStyle(checkedIn ? Color.black : Color.white)
                        .background(checkedIn ? GamificationStyle.mint : GamificationStyle.violet, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .disabled(checkedIn)
            }
            .gamificationCard()

            VStack(alignment: .leading, spacing: 4) {
                Text("This week")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)

                ForEach(days.indices, id: \.self) { index in
                    let complete = index < 3 || (index == 3 && checkedIn)
                    HStack {
                        Text(days[index])
                        Spacer()
                        Label(
                            complete ? "Complete" : (index == 3 ? "Today" : "Upcoming"),
                            systemImage: complete ? "checkmark.circle.fill" : "circle"
                        )
                        .font(.subheadline)
                        .foregroundStyle(complete ? GamificationStyle.mint : Color.secondary)
                    }
                    .padding(.vertical, 6)
                    .accessibilityElement(children: .combine)
                }
            }
            .gamificationCard()
        }
    }
}

// Shared styling for the three gamification views.
enum GamificationStyle {
    static let background = Color(red: 14.0 / 255, green: 14.0 / 255, blue: 20.0 / 255)
    static let card = Color(red: 26.0 / 255, green: 28.0 / 255, blue: 40.0 / 255)
    static let violet = Color(red: 108.0 / 255, green: 43.0 / 255, blue: 217.0 / 255)
    static let mint = Color(red: 0, green: 245.0 / 255, blue: 212.0 / 255)
}

struct GamificationPage<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text(subtitle)
                        .foregroundStyle(.secondary)
                }

                content()
            }
            .padding(20)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(.white)
        .background(GamificationStyle.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}

extension View {
    func gamificationCard() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GamificationStyle.card, in: RoundedRectangle(cornerRadius: 16))
    }
}

#Preview {
    DailyPulseView()
}
