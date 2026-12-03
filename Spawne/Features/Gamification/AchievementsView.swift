//
//  AchievementsView.swift
//  Spawne
//
//  Created by Lujain Saleh on 29/11/2026.
//

import SwiftUI

struct AchievementsView: View {
    private struct Achievement: Identifiable {
        let title: String
        let detail: String
        let icon: String
        let progress: Int
        let goal: Int

        var id: String { title }
        var isUnlocked: Bool { progress >= goal }
    }

    private enum Filter: String, CaseIterable {
        case all = "All"
        case unlocked = "Unlocked"
        case inProgress = "In progress"
    }

    @State private var filter: Filter = .all

    private let achievements = [
        Achievement(title: "First Pulse", detail: "Check in for the first time.", icon: "bolt.fill", progress: 1, goal: 1),
        Achievement(title: "Squad Up", detail: "Join your first lobby.", icon: "person.2.fill", progress: 1, goal: 1),
        Achievement(title: "On a Roll", detail: "Check in seven days in a row.", icon: "flame.fill", progress: 3, goal: 7),
        Achievement(title: "Game Night", detail: "Play five matches.", icon: "gamecontroller.fill", progress: 2, goal: 5)
    ]

    private var visibleAchievements: [Achievement] {
        switch filter {
        case .all: return achievements
        case .unlocked: return achievements.filter { $0.isUnlocked }
        case .inProgress: return achievements.filter { !$0.isUnlocked }
        }
    }

    var body: some View {
        GamificationPage(title: "Achievements", subtitle: "See what you've earned and what's within reach.") {
            Text("\(achievements.filter { $0.isUnlocked }.count) of \(achievements.count) unlocked")
                .font(.headline)
                .foregroundStyle(GamificationStyle.mint)

            Picker("Achievement filter", selection: $filter) {
                ForEach(Filter.allCases, id: \.self) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .pickerStyle(.menu)
            .tint(GamificationStyle.mint)
            .frame(minHeight: 44, alignment: .leading)

            ForEach(visibleAchievements) { achievement in
                VStack(alignment: .leading, spacing: 8) {
                    Label(achievement.title, systemImage: achievement.icon)
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)

                    Text(achievement.detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if achievement.isUnlocked {
                        Label("Unlocked", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(GamificationStyle.mint)
                    } else {
                        ProgressView(value: Double(achievement.progress), total: Double(achievement.goal)) {
                            Text("\(achievement.progress) of \(achievement.goal) complete")
                                .font(.subheadline)
                        }
                        .tint(GamificationStyle.mint)
                        .accessibilityLabel("Achievement progress")
                        .accessibilityValue("\(achievement.progress) of \(achievement.goal) complete")
                    }
                }
                .gamificationCard()
            }
        }
    }
}

#Preview {
    AchievementsView()
}
