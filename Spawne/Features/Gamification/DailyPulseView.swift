//
//  DailyPulseView.swift
//  Spawne
//
//  Created by Lujain Saleh on 29/11/2026.
//

import SwiftUI
import UIKit

struct DailyPulseView: View {
    @State private var checkedIn = false

    private let days = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    var body: some View {
        GamificationPage(title: "Daily Pulse", subtitle: "Check in and keep your streak going.") {
            VStack(alignment: .leading, spacing: 16) {
                Label("CURRENT STREAK", systemImage: "flame.fill")
                    .font(.caption.bold())
                    .foregroundStyle(GamificationStyle.statusAccent)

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
                        .foregroundStyle(complete ? GamificationStyle.statusAccent : Color.secondary)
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
    static let background = adaptive(light: 0xF4F2FA, dark: 0x0E0E14)
    static let card = adaptive(light: 0xFFFFFF, dark: 0x1A1C28)
    static let statusAccent = adaptive(light: 0x006B5C, dark: 0x00F5D4)
    static let violet = Color(uiColor: color(0x6C2BD9))
    static let mint = Color(uiColor: color(0x00F5D4))

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            color(traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    private static func color(_ hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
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
        .background(GamificationStyle.background.ignoresSafeArea())
    }
}

extension View {
    func gamificationCard() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GamificationStyle.card, in: RoundedRectangle(cornerRadius: 16))
    }
}

#Preview("Light") {
    DailyPulseView()
        .preferredColorScheme(.light)
}

#Preview("Dark") {
    DailyPulseView()
        .preferredColorScheme(.dark)
}
