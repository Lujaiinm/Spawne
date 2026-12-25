import SwiftUI

struct AchievementsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = DropStore.shared
    @State private var filter: Filter = .all

    private enum Filter: String, CaseIterable {
        case all = "All"
        case unlocked = "Unlocked"
        case inProgress = "In progress"
    }

    private struct Achievement: Identifiable {
        let id: String
        let title: String
        let detail: String
        let icon: String
        let progress: Int
        let goal: Int

        var isUnlocked: Bool { progress >= goal }
    }

    private var achievements: [Achievement] {
        [
            Achievement(
                id: "first_pulse",
                title: "First Pulse",
                detail: "Complete your first Daily Drop.",
                icon: "bolt.fill",
                // bestStreakCount also covers players who played before Sprint 4.
                progress: (store.dropsPlayed > 0 || store.bestStreakCount > 0) ? 1 : 0,
                goal: 1
            ),
            Achievement(
                id: "perfect_drop",
                title: "Perfect Drop",
                detail: "Answer all three Daily Drop questions correctly.",
                icon: "star.fill",
                progress: min(store.perfectDrops, 1),
                goal: 1
            ),
            Achievement(
                id: "on_a_roll",
                title: "On a Roll",
                detail: "Build a seven-day streak.",
                icon: "flame.fill",
                progress: min(store.bestStreakCount, 7),
                goal: 7
            ),
            Achievement(
                id: "twelve_day_legend",
                title: "12-Day Legend",
                detail: "Reach the 12-day streak milestone.",
                icon: "crown.fill",
                progress: min(store.bestStreakCount, 12),
                goal: 12
            ),
            Achievement(
                id: "sharp_shooter",
                title: "Sharp Shooter",
                detail: "Get 30 Daily Drop answers right.",
                icon: "scope",
                progress: min(store.totalCorrect, 30),
                goal: 30
            ),
            Achievement(
                id: "theme_collector",
                title: "Style Collector",
                detail: "Buy three reward themes. The free Neon Fade theme does not count.",
                icon: "paintpalette.fill",
                progress: min(store.purchasedThemeCount, 3),
                goal: 3
            )
        ]
    }

    private var unlockedCount: Int {
        achievements.filter(\.isUnlocked).count
    }

    private var visibleAchievements: [Achievement] {
        switch filter {
        case .all:
            return achievements
        case .unlocked:
            return achievements.filter(\.isUnlocked)
        case .inProgress:
            return achievements.filter { !$0.isUnlocked }
        }
    }

    private var gold: Color { PT.gold }
    private var mint: Color { PT.success }

    var body: some View {
        ZStack {
            PTBackground()

            VStack(spacing: 0) {
                PTIconHeader(
                    icon: "trophy",
                    tint: gold,
                    caption: "Progress & badges",
                    title: "Achievements"
                ) {
                    dismiss()
                }

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        summaryCard
                        filterPills

                        VStack(spacing: 12) {
                            ForEach(visibleAchievements) { achievement in
                                achievementCard(achievement)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 120)
                }
            }

            if store.isLoading && !store.isReady {
                ProgressView("Loading achievements…")
                    .tint(PT.accent)
                    .padding(18)
                    .background(PT.card, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .task { store.start() }
        .preferredColorScheme(.dark)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Summary

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("UNLOCKED")
                .font(.system(size: 9, weight: .bold))
                .tracking(1.4)
                .foregroundColor(PT.textSecondary)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(unlockedCount)")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(.white)
                Text("of \(achievements.count)")
                    .font(.system(size: 14))
                    .foregroundColor(PT.textSecondary)
            }

            progressBar(value: unlockedCount, goal: achievements.count, tint: gold)

            HStack {
                Label("Best streak: \(store.bestStreakCount) \(store.bestStreakCount == 1 ? "day" : "days")", systemImage: "flame.fill")
                Spacer()
                Text("\(store.points) SP")
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(PT.textSecondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [PT.glow.opacity(0.28), PT.card],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(PT.accent.opacity(0.35), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(unlockedCount) of \(achievements.count) achievements unlocked. Best streak \(store.bestStreakCount) \(store.bestStreakCount == 1 ? "day" : "days").")
    }

    // MARK: Filters

    private var filterPills: some View {
        HStack(spacing: 8) {
            ForEach(Filter.allCases, id: \.self) { option in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { filter = option }
                } label: {
                    Text(option.rawValue)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(Capsule().fill(filter == option ? PT.accent : PT.card))
                        .overlay(
                            Capsule().stroke(
                                filter == option ? Color.clear : PT.stroke,
                                lineWidth: 1
                            )
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(filter == option ? .isSelected : [])
            }
        }
    }

    // MARK: Achievement cards

    private func achievementCard(_ achievement: Achievement) -> some View {
        let tint = achievement.isUnlocked ? mint : PT.highlight

        return HStack(spacing: 14) {
            PTIconTile(systemName: achievement.icon, tint: tint, size: 44)

            VStack(alignment: .leading, spacing: 6) {
                Text(achievement.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)

                Text(achievement.detail)
                    .font(.system(size: 11))
                    .foregroundColor(PT.textSecondary)

                if achievement.isUnlocked {
                    Label("Unlocked", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(mint)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        progressBar(
                            value: achievement.progress,
                            goal: achievement.goal,
                            tint: tint
                        )
                        Text("\(achievement.progress) of \(achievement.goal) complete")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(PT.textSecondary)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .ptCard(radius: 18)
        .accessibilityElement(children: .combine)
    }

    private func progressBar(value: Int, goal: Int, tint: Color) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule()
                    .fill(tint)
                    .frame(
                        width: geometry.size.width * CGFloat(min(value, goal)) / CGFloat(max(goal, 1))
                    )
            }
        }
        .frame(height: 6)
    }
}

#Preview {
    NavigationStack { AchievementsView() }
}
