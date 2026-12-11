import SwiftUI

// Requires PrototypeTheme.swift and RewardsView.swift (for PTIconHeader).
// No Achievements screen was in the prototype, so this reuses the same design language.

struct AchievementsView: View {
    @Environment(\.dismiss) private var dismiss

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

    private let gold = Color(red: 0.98, green: 0.78, blue: 0.35)
    private let mint = Color(red: 0.40, green: 0.90, blue: 0.75)

    private var unlockedCount: Int { achievements.filter { $0.isUnlocked }.count }

    private var visible: [Achievement] {
        switch filter {
        case .all: return achievements
        case .unlocked: return achievements.filter { $0.isUnlocked }
        case .inProgress: return achievements.filter { !$0.isUnlocked }
        }
    }

    var body: some View {
        ZStack {
            PTBackground()
            VStack(spacing: 0) {
                PTIconHeader(icon: "trophy",
                             tint: gold,
                             caption: "Progress & badges",
                             title: "Achievements") { dismiss() }

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        summaryCard
                        filterPills
                        VStack(spacing: 12) {
                            ForEach(visible) { achievementCard($0) }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 120)   // clears the floating tab bar
                }
            }
        }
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
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(red: 0.14, green: 0.10, blue: 0.28),
                             Color(red: 0.08, green: 0.07, blue: 0.16)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .stroke(PT.purple.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(unlockedCount) of \(achievements.count) achievements unlocked")
    }

    // MARK: Filter pills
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
                        .overlay(Capsule().stroke(filter == option ? Color.clear : PT.stroke, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(filter == option ? .isSelected : [])
            }
        }
    }

    // MARK: Cards
    private func achievementCard(_ a: Achievement) -> some View {
        let tint = a.isUnlocked ? mint : Color(red: 0.55, green: 0.50, blue: 0.98)

        return HStack(spacing: 14) {
            PTIconTile(systemName: a.icon, tint: tint, size: 44)

            VStack(alignment: .leading, spacing: 6) {
                Text(a.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                Text(a.detail)
                    .font(.system(size: 11))
                    .foregroundColor(PT.textSecondary)

                if a.isUnlocked {
                    Label("Unlocked", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(mint)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        progressBar(value: a.progress, goal: a.goal, tint: tint)
                        Text("\(a.progress) of \(a.goal) complete")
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
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule()
                    .fill(tint)
                    .frame(width: geo.size.width * CGFloat(value) / CGFloat(max(goal, 1)))
            }
        }
        .frame(height: 6)
    }
}

#Preview {
    NavigationStack { AchievementsView() }
}
