import SwiftUI

struct AchievementsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = DropStore.shared
    @State private var filter: Filter = .all
    @State private var claimCount = 0

    private enum Filter: String, CaseIterable {
        case all = "All"
        case unlocked = "Unlocked"
        case inProgress = "In progress"
    }

    private var achievements: [Achievement] { AchievementCatalog.all }

    private var unlockedCount: Int {
        achievements.filter { store.isUnlocked($0) }.count
    }

    /// Rewards that are ready come first, then the ones in progress, then the claimed ones.
    private var visibleAchievements: [Achievement] {
        let ready = achievements.filter { store.canClaim($0) }
        let locked = achievements.filter { !store.isUnlocked($0) }
        let claimed = achievements.filter { store.claimedAchievements.contains($0.id) }
        switch filter {
        case .all: return ready + locked + claimed
        case .unlocked: return ready + claimed
        case .inProgress: return locked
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
                    caption: "Goals that pay Spawne Points",
                    title: "Achievements"
                ) {
                    dismiss()
                }

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        dailyGoalsCard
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
        .sensoryFeedback(.success, trigger: claimCount)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Summary

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ACHIEVEMENTS UNLOCKED")
                .font(.system(size: 9, weight: .bold))
                .tracking(1.4)
                .foregroundColor(PT.textSecondary)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(unlockedCount)")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(PT.text)
                Text("of \(achievements.count)")
                    .font(.system(size: 14))
                    .foregroundColor(PT.textSecondary)
            }

            progressBar(value: unlockedCount, goal: achievements.count, tint: gold)

            HStack {
                Label("Best streak: \(store.bestStreakCount) \(store.bestStreakCount == 1 ? "day" : "days")", systemImage: "flame.fill")
                Spacer()
                Text("\(store.points.formatted()) SP")
                    .contentTransition(.numericText())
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
                        .foregroundColor(filter == option ? .white : PT.text)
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

    // MARK: Daily goals

    private var dailyGoalsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Daily goals")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(PT.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("New at midnight")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(PT.textSecondary)
            }

            ForEach(DailyGoal.allCases) { goal in
                HStack(spacing: 12) {
                    Image(systemName: goal.icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(store.isReached(goal) ? mint : PT.textSecondary)
                        .frame(width: 22)
                        .accessibilityHidden(true)
                    Text(goal.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(PT.text)
                    Spacer(minLength: 4)
                    rewardStatus(goal.reward, name: goal.title, isClaimed: store.isClaimed(goal),
                                 canClaim: store.canClaim(goal)) {
                        claim { try await store.claimDailyGoal(goal) }
                    }
                }
                .frame(minHeight: 32)
            }
        }
        .padding(16)
        .ptCard(radius: 20, stroke: gold.opacity(0.35))
    }

    // MARK: Claiming

    @ViewBuilder
    private func rewardStatus(_ reward: Int, name: String, isClaimed: Bool, canClaim: Bool,
                              action: @escaping () -> Void) -> some View {
        if isClaimed {
            Label("Claimed", systemImage: "checkmark.circle.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(mint)
        } else if canClaim {
            Button("Claim \(reward) SP", action: action)
                .font(.system(size: 12, weight: .bold))
                .buttonStyle(.borderedProminent)
                .tint(PT.accent)
                .disabled(store.isUpdatingReward)
                .accessibilityLabel("Claim \(reward) points for \(name)")
        } else {
            Text("+\(reward) SP")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(gold)
        }
    }

    private func claim(_ action: @escaping () async throws -> Void) {
        let session = store.accountSessionID
        Task {
            do {
                try await action()
                claimCount += 1
            } catch {
                guard store.accountSessionID == session, !(error is CancellationError) else { return }
                store.issue = error.localizedDescription
            }
        }
    }

    // MARK: Achievement cards

    private func achievementCard(_ achievement: Achievement) -> some View {
        let isUnlocked = store.isUnlocked(achievement)
        let progress = store.progress(of: achievement)
        let tint = isUnlocked ? mint : PT.highlight

        return HStack(spacing: 14) {
            PTIconTile(systemName: achievement.icon, tint: tint, size: 44)

            VStack(alignment: .leading, spacing: 6) {
                Text(achievement.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(PT.text)

                Text(achievement.detail)
                    .font(.system(size: 11))
                    .foregroundColor(PT.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !isUnlocked {
                    progressBar(value: progress, goal: achievement.goal, tint: tint)
                    Text("\(progress) of \(achievement.goal) complete")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(PT.textSecondary)
                }
            }

            Spacer(minLength: 0)

            rewardStatus(achievement.reward, name: achievement.title,
                         isClaimed: store.claimedAchievements.contains(achievement.id),
                         canClaim: store.canClaim(achievement)) {
                claim { try await store.claimAchievement(achievement) }
            }
        }
        .padding(14)
        .ptCard(radius: 18, stroke: store.canClaim(achievement) ? gold.opacity(0.5) : PT.stroke)
        .accessibilityElement(children: .contain)
    }

    private func progressBar(value: Int, goal: Int, tint: Color) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(PT.text.opacity(0.08))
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
