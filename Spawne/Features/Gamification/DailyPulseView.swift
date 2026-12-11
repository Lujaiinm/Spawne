import SwiftUI

// Requires PrototypeTheme.swift and RewardsView.swift (for PTIconHeader).

struct DailyDropView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var selected: Int? = nil
    @State private var isLocked = false
    @State private var streak = 7

    // Mock data, same as the prototype
    private let question = "Which Valorant map has three bomb sites?"
    private let options = ["Bind", "Haven", "Split", "Ascent"]
    private let correctIndex = 1
    private let weekdays = ["M", "T", "W", "T", "F", "S", "S"]
    private let todayIndex = 6
    private let bestStreak = 12

    private let flame = Color(red: 0.98, green: 0.62, blue: 0.25)
    private let doneFill = Color(red: 0.17, green: 0.27, blue: 0.17)
    private let doneStroke = Color(red: 0.35, green: 0.60, blue: 0.40)
    private let mint = Color(red: 0.40, green: 0.90, blue: 0.75)
    private let selectedTint = Color(red: 0.50, green: 0.45, blue: 0.98)

    private var gotItRight: Bool { selected == correctIndex }

    var body: some View {
        ZStack {
            PTBackground()
            VStack(spacing: 0) {
                PTIconHeader(icon: "bolt",
                             tint: Color(red: 0.55, green: 0.50, blue: 0.98),
                             caption: "Mini game · \(streak) day streak",
                             title: "Daily Drop") { dismiss() }

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        streakCard
                        questionCard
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

    // MARK: Streak card
    private var streakCard: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 24))
                    .foregroundColor(flame)
                    .frame(width: 52, height: 52)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(flame.opacity(0.18)))

                VStack(alignment: .leading, spacing: 2) {
                    Text("CURRENT STREAK")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.2)
                        .foregroundColor(flame.opacity(0.9))
                    Text("\(streak) days")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.white)
                    Text("Best: \(bestStreak) days")
                        .font(.system(size: 10))
                        .foregroundColor(PT.textSecondary)
                }
                Spacer()
            }

            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)

            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    dayDot(i).frame(maxWidth: .infinity)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(red: 0.16, green: 0.11, blue: 0.08),
                             Color(red: 0.09, green: 0.07, blue: 0.07)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
            .stroke(flame.opacity(0.25), lineWidth: 1))
    }

    private func dayDot(_ i: Int) -> some View {
        let done = i < todayIndex || (i == todayIndex && isLocked)
        let isToday = i == todayIndex && !isLocked
        return ZStack {
            Circle().fill(done ? doneFill : Color.clear)
            Circle().stroke(done ? doneStroke : (isToday ? PT.accent : Color.white.opacity(0.15)),
                            lineWidth: isToday ? 1.5 : 1)
            if done {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(mint)
            } else {
                Text(weekdays[i])
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(isToday ? PT.accent : PT.textSecondary)
            }
        }
        .frame(width: 34, height: 34)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(weekdays[i]), \(done ? "complete" : (isToday ? "today" : "upcoming"))")
    }

    // MARK: Question card
    private var questionCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("TODAY'S QUESTION")
                .font(.system(size: 9, weight: .bold))
                .tracking(1.4)
                .foregroundColor(PT.textSecondary)

            Text(question)
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(.white)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 10) {
                ForEach(options.indices, id: \.self) { i in
                    Button {
                        if !isLocked { selected = i }
                    } label: {
                        optionRow(i)
                    }
                    .buttonStyle(.plain)
                    .disabled(isLocked)
                }
            }

            if isLocked {
                Text(gotItRight
                     ? "Correct! +50 SP added to your balance."
                     : "Not quite, the answer is \(options[correctIndex]). Your streak is safe.")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(gotItRight ? mint : PT.textSecondary)
            }

            PTPrimaryButton(title: isLocked ? "Come back tomorrow" : "Lock in answer") {
                lockIn()
            }
            .disabled(selected == nil || isLocked)
            .opacity(selected == nil || isLocked ? 0.55 : 1)
        }
        .padding(16)
        .ptCard(radius: 24)
    }

    private func optionRow(_ i: Int) -> some View {
        let letter = ["A", "B", "C", "D", "E", "F"][i]
        let isSelected = selected == i
        let isCorrect = isLocked && i == correctIndex
        let isWrong = isLocked && isSelected && i != correctIndex

        let fill: Color = isCorrect ? doneFill.opacity(0.7)
            : isWrong ? PT.danger.opacity(0.12)
            : isSelected ? selectedTint.opacity(0.16)
            : Color.white.opacity(0.02)
        let stroke: Color = isCorrect ? doneStroke
            : isWrong ? PT.danger.opacity(0.6)
            : isSelected ? selectedTint
            : PT.stroke

        return HStack(spacing: 12) {
            Text(letter)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white.opacity(0.85))
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.07)))

            Text(options[i])
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.white)

            Spacer()

            if isCorrect {
                Image(systemName: "checkmark.circle.fill").foregroundColor(mint)
            } else if isWrong {
                Image(systemName: "xmark.circle.fill").foregroundColor(PT.danger)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(fill))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .stroke(stroke, lineWidth: isSelected || isCorrect ? 1.5 : 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Option \(letter), \(options[i])")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func lockIn() {
        guard selected != nil, !isLocked else { return }
        withAnimation(.easeInOut(duration: 0.25)) {
            isLocked = true
            streak += 1
        }
    }
}

#Preview {
    NavigationStack { DailyDropView() }
}
