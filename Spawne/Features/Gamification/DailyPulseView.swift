import SwiftUI

struct DailyDropView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = DropStore.shared
    @State private var selected: Int?

    // The Sprint 1 prototype's Daily Drop question is retained.
    private let question = "Which Valorant map has three bomb sites?"
    private let options = GamificationRules.answerOptions
    private let correctIndex = GamificationRules.correctAnswerIndex

    private let flame = Color(red: 0.98, green: 0.62, blue: 0.25)
    private let doneFill = Color(red: 0.17, green: 0.27, blue: 0.17)
    private let doneStroke = Color(red: 0.35, green: 0.60, blue: 0.40)
    private let mint = Color(red: 0.40, green: 0.90, blue: 0.75)
    private let selectedTint = Color(red: 0.50, green: 0.45, blue: 0.98)

    private var isLocked: Bool { store.hasPlayedToday }
    private var gotItRight: Bool { store.dailyDropWasCorrect == true }
    private var canChoose: Bool { store.isReady && !store.isSubmitting && store.canPlayToday }
    private var submitDisabled: Bool { selected == nil || !canChoose }

    var body: some View {
        ZStack {
            PTBackground()

            VStack(spacing: 0) {
                PTIconHeader(
                    icon: "bolt",
                    tint: Color(red: 0.55, green: 0.50, blue: 0.98),
                    caption: "Mini game · \(store.streakCount) day streak",
                    title: "Daily Drop"
                ) {
                    dismiss()
                }

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        streakCard
                        questionCard

                        NavigationLink {
                            AchievementsView()
                        } label: {
                            Label("View achievements", systemImage: "trophy.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(store.theme.secondaryAccentColor)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .ptCard(radius: 16)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 120)
                }
            }

            if store.isLoading && !store.isReady {
                ProgressView("Loading your progress…")
                    .tint(store.theme.accentColor)
                    .padding(18)
                    .background(store.theme.cardColor, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .task {
            store.start()
            restoreSavedAnswer()
        }
        .onChange(of: store.isReady) { _, ready in
            if ready { restoreSavedAnswer() }
        }
        .onChange(of: store.dailyDropLastPlayedDate) { _, _ in
            restoreSavedAnswer()
        }
        .onChange(of: store.currentDayKey) { _, _ in
            restoreSavedAnswer()
        }
        .preferredColorScheme(.dark)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: - 12-day streak tracker

    private var streakCard: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 24))
                    .foregroundColor(flame)
                    .frame(width: 52, height: 52)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(flame.opacity(0.18))
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text("CURRENT STREAK")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.2)
                        .foregroundColor(flame.opacity(0.9))
                    Text("\(store.streakCount) \(store.streakCount == 1 ? "day" : "days")")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.white)
                    Text("Best: \(store.bestStreakCount) \(store.bestStreakCount == 1 ? "day" : "days")")
                        .font(.system(size: 10))
                        .foregroundColor(PT.textSecondary)
                }

                Spacer()
            }

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)

            HStack(spacing: 6) {
                ForEach(0..<12, id: \.self) { day in
                    streakDay(day)
                        .frame(maxWidth: .infinity)
                }
            }

            HStack {
                Text("12-day streak milestone")
                Spacer()
                Text("\(min(store.streakCount, 12))/12")
                    .fontWeight(.bold)
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundColor(PT.textSecondary)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [flame.opacity(0.12), store.theme.cardColor],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(flame.opacity(0.25), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }

    private func streakDay(_ index: Int) -> some View {
        let isComplete = index < min(store.streakCount, 12)
        let isNext = !isComplete && index == min(store.streakCount, 11)

        return ZStack {
            Circle()
                .fill(isComplete ? doneFill : Color.clear)
            Circle()
                .stroke(
                    isComplete ? doneStroke : (isNext ? store.theme.accentColor : Color.white.opacity(0.15)),
                    lineWidth: isNext ? 1.5 : 1
                )

            if isComplete {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(mint)
            } else {
                Text("\(index + 1)")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(isNext ? store.theme.accentColor : PT.textSecondary)
            }
        }
        .frame(width: 25, height: 25)
        .accessibilityLabel("Day \(index + 1), \(isComplete ? "completed" : (isNext ? "next" : "not completed"))")
    }

    // MARK: - Daily question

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
                ForEach(options.indices, id: \.self) { index in
                    Button {
                        if canChoose {
                            selected = index
                        }
                    } label: {
                        optionRow(index)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canChoose)
                }
            }

            if isLocked {
                Text(
                    gotItRight
                        ? "Correct! +50 SP added to your balance."
                        : "Not quite. The answer is \(options[correctIndex]). Your check-in keeps your streak going."
                )
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(gotItRight ? mint : PT.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            } else if !store.canPlayToday {
                Text("Check your device date and time. Your last Daily Drop was recorded on a later date.")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(PT.textSecondary)
            } else if store.isSubmitting {
                HStack(spacing: 8) {
                    ProgressView().tint(store.theme.accentColor)
                    Text("Saving your answer…")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(PT.textSecondary)
                }
            }

            PTPrimaryButton(
                title: isLocked ? "Come back tomorrow" : (!store.canPlayToday ? "Check device date" : (store.isSubmitting ? "Saving…" : "Lock in answer"))
            ) {
                lockIn()
            }
            .disabled(submitDisabled)
            .opacity(submitDisabled ? 0.55 : 1)
        }
        .padding(16)
        .ptCard(radius: 24)
    }

    private func optionRow(_ index: Int) -> some View {
        let letter = ["A", "B", "C", "D"][index]
        let isSelected = selected == index
        let isCorrect = isLocked && index == correctIndex
        let isWrong = isLocked && isSelected && !gotItRight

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
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(0.07))
                )

            Text(options[index])
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.white)

            Spacer()

            if isCorrect {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(mint)
            } else if isWrong {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(PT.danger)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(fill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(stroke, lineWidth: isSelected || isCorrect ? 1.5 : 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Option \(letter), \(options[index])")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Actions

    private func restoreSavedAnswer() {
        selected = store.hasPlayedToday ? store.dailyDropSelectedAnswer : nil
    }

    private func lockIn() {
        guard let selected, canChoose else { return }
        let day = store.currentDayKey
        let session = store.accountSessionID

        Task {
            do {
                try await store.submitDailyAnswer(
                    selectedAnswer: selected,
                    forDay: day
                )
            } catch {
                guard store.accountSessionID == session, !(error is CancellationError) else { return }
                store.issue = error.localizedDescription
            }
        }
    }
}

#Preview {
    NavigationStack { DailyDropView() }
}
