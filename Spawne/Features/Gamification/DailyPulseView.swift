import SwiftUI

struct DailyDropView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var store = DropStore.shared

    /// Question index -> chosen option index, for today's questions only.
    @State private var choices: [Int: Int] = [:]
    @State private var step = 0
    @State private var showRules = false
    @State private var confettiStart: Date?
    @State private var useDoublePoints = false
    @State private var retryQuestion: Int?
    @State private var retryChoice: Int?
    @State private var evolvedStage: PetStage?
    @State private var isAdmin = false

    private var questions: [DailyDropQuestion] { store.todaysQuestions }
    private var record: DailyDropRecord? { store.todayRecord }
    private var isBusy: Bool { store.isSubmitting || store.isLoading }
    private var allAnswered: Bool { choices.count == questions.count }

    var body: some View {
        ZStack {
            PTBackground()

            VStack(spacing: 0) {
                PTIconHeader(
                    icon: "bolt",
                    tint: PT.accent,
                    caption: "Mini game · \(dayText(store.streakCount)) streak",
                    title: "Daily Drop"
                ) {
                    dismiss()
                }

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        streakCard

                        if let record {
                            if record.scored {
                                resultCard(record)
                            } else {
                                scoringCard
                            }
                        } else if store.hasPlayedToday {
                            // Played today on another device and the history is still loading.
                            scoringCard
                        } else if questions.isEmpty {
                            loadingQuestionsCard
                        } else {
                            questionCard
                        }

                        goalsLink

                        StreakReminderCard()

                        calendarCard
                        rulesCard

                        if isAdmin {
                            NavigationLink {
                                QuestionBankView()
                            } label: {
                                Label("Question bank (admin)", systemImage: "tray.and.arrow.down.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(PT.highlight)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .ptCard(radius: 16)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 120)
                }
            }

            if store.isLoading && !store.isReady {
                ProgressView("Loading your progress…")
                    .tint(PT.accent)
                    .padding(18)
                    .background(PT.card, in: RoundedRectangle(cornerRadius: 16))
            }

            if let confettiStart {
                ConfettiBurst(start: confettiStart)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .task { store.start() }
        .task {
            // Only decides whether the link is shown; the rules check the claim again.
            isAdmin = (try? await AuthService.shared.tournamentAccess().isAdmin) ?? false
        }
        .sheet(item: $evolvedStage) { stage in
            PetEvolvedSheet(stage: stage, outfit: store.petOutfit)
                .presentationDetents([.medium, .large])
        }
        // A new day, or an import while this screen is open, brings new questions.
        .onChange(of: store.todaysQuestions) { _, _ in
            choices = [:]
            step = 0
            useDoublePoints = false
            retryQuestion = nil
            retryChoice = nil
        }
        .onChange(of: store.removedOptions) { _, removed in
            for (question, letters) in removed {
                if let choice = choices[question], letters.contains(GamificationRules.answerLetters[choice]) {
                    choices[question] = nil
                }
            }
        }
        .onChange(of: store.latestScoredDay) { _, day in
            guard let day, let result = store.history[day] else { return }
            // These answers are finished, so the next Drop starts empty.
            choices = [:]
            step = 0
            useDoublePoints = false
            celebrateStreak(result)
            guard result.correctCount > 0, !reduceMotion else { return }
            let start = Date()
            confettiStart = start
            Task {
                try? await Task.sleep(for: .seconds(ConfettiBurst.duration))
                if confettiStart == start { confettiStart = nil }
            }
        }
        .sensoryFeedback(.success, trigger: store.latestScoredDay)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var goalsLink: some View {
        let waiting = store.claimableCount

        return NavigationLink {
            AchievementsView()
        } label: {
            HStack(spacing: 12) {
                PTIconTile(systemName: "trophy.fill", tint: PT.gold, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daily goals & achievements")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(PT.text)
                    Text(waiting > 0 ? "\(waiting) \(waiting == 1 ? "reward" : "rewards") ready to claim"
                         : "Earn extra Spawne Points")
                        .font(.system(size: 11, weight: waiting > 0 ? .bold : .regular))
                        .foregroundColor(waiting > 0 ? PT.gold : PT.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(PT.textSecondary)
            }
            .padding(14)
            .ptCard(radius: 18, stroke: waiting > 0 ? PT.gold.opacity(0.5) : PT.stroke)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Streak

    private var streakCard: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .topTrailing) {
                TimelineView(.everyMinute) { context in
                    StreakPetView(stage: store.petStage, mood: store.petMood(at: context.date),
                                  outfit: store.petOutfit, size: 170)
                }
                .grayscale(store.streakCount > 0 ? 0 : 0.9)
                .opacity(store.streakCount > 0 ? 1 : 0.6)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)

                VStack(alignment: .trailing, spacing: 6) {
                    multiplierBadge
                    shieldBadge
                }
            }

            VStack(spacing: 2) {
                Text(store.streakCount > 0 ? store.petStage.name.uppercased() : "WAITING FOR YOU")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.4)
                    .foregroundColor(PT.flame)
                Text("\(dayText(store.streakCount)) streak")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(PT.text)
                    .contentTransition(.numericText())
                Text("Best: \(dayText(store.bestStreakCount))")
                    .font(.system(size: 11))
                    .foregroundColor(PT.textSecondary)
            }

            Text(streakMessage)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(PT.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .fixedSize(horizontal: false, vertical: true)

            Rectangle()
                .fill(PT.text.opacity(0.08))
                .frame(height: 1)

            PetEvolutionPath(streak: store.streakCount)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [PT.flame.opacity(0.12), PT.card],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(PT.flame.opacity(0.25), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }

    private var multiplierBadge: some View {
        Text(multiplierText(store.currentMultiplier))
            .font(.system(size: 12, weight: .heavy))
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(PT.accent))
            .accessibilityLabel("Streak bonus \(multiplierText(store.currentMultiplier))")
    }

    private var shieldBadge: some View {
        HStack(spacing: 3) {
            ForEach(0..<GamificationRules.maxShields, id: \.self) { index in
                Image(systemName: index < store.streakShields ? "shield.fill" : "shield")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(index < store.streakShields ? PT.highlight : PT.textSecondary.opacity(0.5))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(store.streakShields) of \(GamificationRules.maxShields) Streak Shields")
    }

    private var streakMessage: String {
        switch store.streakState {
        case .playedToday:
            return "Streak secured for today. The next Drop unlocks at midnight (Bahrain time)."
        case .continuesToday:
            return "Play today to keep your streak and raise your bonus to \(multiplierText(store.currentMultiplier))."
        case .protectedByShield:
            return "Your pet is sad because you missed yesterday. Play today and a Streak Shield will save your streak."
        case .none:
            return store.recordedStreak > 0
                ? "Your streak ended, and your pet is kept in Past pets on your profile. Play today to get a new egg."
                : "Answer today's Drop to start your streak. Every day in a row raises your bonus, up to ×2.0."
        }
    }

    // MARK: - Questions

    private var questionCard: some View {
        let question = questions[min(step, questions.count - 1)]

        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("QUESTION \(step + 1) OF \(questions.count)")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1.4)
                    .foregroundColor(PT.textSecondary)
                Spacer()
                Text(question.category)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(PT.highlight)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(PT.highlight.opacity(0.14)))
            }

            progressDots

            Text(question.prompt)
                .font(.system(size: 21, weight: .semibold))
                .foregroundColor(PT.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .id(question.id)
                .transition(.opacity)

            VStack(spacing: 10) {
                ForEach(question.options.indices, id: \.self) { index in
                    let isRemoved = store.removedOptions[step]?.contains(GamificationRules.answerLetters[index]) == true
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { choices[step] = index }
                    } label: {
                        optionRow(letter: GamificationRules.answerLetters[index],
                                  text: question.options[index],
                                  isSelected: choices[step] == index)
                            .opacity(isRemoved ? 0.3 : 1)
                    }
                    .buttonStyle(.plain)
                    .disabled(!store.canPlayToday || isBusy || isRemoved)
                    .accessibilityHint(isRemoved ? "Removed by your Hint" : "")
                }
            }

            powerUpControls

            Text(potentialRewardText)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(PT.textSecondary)

            if store.isSubmitting {
                HStack(spacing: 8) {
                    ProgressView().tint(PT.accent)
                    Text("Locking in your answers…")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(PT.textSecondary)
                }
            }

            HStack(spacing: 10) {
                if step > 0 {
                    Button {
                        withAnimation { step -= 1 }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(PT.text)
                            .frame(width: 48, height: 48)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PT.text.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)
                    .accessibilityLabel("Previous question")
                }

                let isLast = step == questions.count - 1
                let disabled = choices[step] == nil || !store.canPlayToday || isBusy || (isLast && !allAnswered)
                PTPrimaryButton(title: isLast ? (store.isSubmitting ? "Saving…" : "Lock in answers") : "Next question") {
                    if isLast {
                        lockIn()
                    } else {
                        withAnimation { step += 1 }
                    }
                }
                .disabled(disabled)
                .opacity(disabled ? 0.55 : 1)
            }
        }
        .padding(16)
        .ptCard(radius: 24)
    }

    private var loadingQuestionsCard: some View {
        VStack(spacing: 12) {
            ProgressView().tint(PT.accent)
            Text(store.questionsError ?? "Getting today's questions…")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(PT.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .ptCard(radius: 24)
    }

    // MARK: Power-ups before locking

    private var powerUpControls: some View {
        let hints = store.held(.hint)
        let doubles = store.held(.doublePoints)
        let isHintUsed = store.removedOptions[step] != nil
        let canHint = store.questionSource == .api && !isHintUsed && hints > 0
            && store.canPlayToday && !isBusy && !store.isUsingPowerUp

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button { useHint() } label: {
                    powerUpLabel(.hint, text: isHintUsed ? "Hint used" : "Hint (\(hints))", isOn: isHintUsed)
                }
                .buttonStyle(.plain)
                .disabled(!canHint)
                .opacity(canHint || isHintUsed ? 1 : 0.5)
                .accessibilityHint(PowerUp.hint.detail)

                Button { withAnimation { useDoublePoints.toggle() } } label: {
                    powerUpLabel(.doublePoints, text: "Double Points (\(doubles))", isOn: useDoublePoints)
                }
                .buttonStyle(.plain)
                .disabled(doubles == 0 || !store.canPlayToday || isBusy)
                .opacity(doubles > 0 ? 1 : 0.5)
                .accessibilityAddTraits(useDoublePoints ? .isSelected : [])
                .accessibilityHint(PowerUp.doublePoints.detail)
            }

            if store.questionSource == .bank && hints > 0 {
                Text("Hints work with the online questions. Today's Drop uses the built-in ones.")
                    .font(.system(size: 10))
                    .foregroundColor(PT.textSecondary)
            } else if hints == 0 && doubles == 0 {
                Text("Get power-ups in Rewards with your Spawne Points.")
                    .font(.system(size: 10))
                    .foregroundColor(PT.textSecondary)
            }
        }
    }

    private func powerUpLabel(_ powerUp: PowerUp, text: String, isOn: Bool) -> some View {
        Label(text, systemImage: powerUp.icon)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(isOn ? PT.onHighlight : PT.highlight)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(Capsule().fill(isOn ? PT.highlight : PT.highlight.opacity(0.14)))
    }

    private var progressDots: some View {
        HStack(spacing: 6) {
            ForEach(questions.indices, id: \.self) { index in
                Capsule()
                    .fill(index == step ? PT.accent : (choices[index] != nil ? PT.accent.opacity(0.45) : PT.text.opacity(0.1)))
                    .frame(height: 4)
            }
        }
        .accessibilityHidden(true)
    }

    private var potentialRewardText: String {
        let streak = store.nextStreakOutcome.streak
        let multiplier = GamificationRules.multiplierPercent(streak: streak)
        let best = GamificationRules.score(correctCount: GamificationRules.questionsPerDrop,
                                           multiplier: multiplier, doublePoints: useDoublePoints)
        return "Up to \(best) SP today: 40 SP per correct answer, +30 for 3/3, \(multiplierText(multiplier)) streak bonus\(useDoublePoints ? ", then doubled" : "")."
    }

    private func optionRow(letter: String, text: String, isSelected: Bool,
                           state: AnswerState = .neutral) -> some View {
        let fill: Color
        let stroke: Color
        switch state {
        case .correct:
            fill = PT.success.opacity(0.14)
            stroke = PT.success.opacity(0.8)
        case .wrong:
            fill = PT.danger.opacity(0.12)
            stroke = PT.danger.opacity(0.6)
        case .neutral:
            fill = isSelected ? PT.accent.opacity(0.18) : PT.text.opacity(0.02)
            stroke = isSelected ? PT.accent : PT.stroke
        }

        return HStack(spacing: 12) {
            Text(letter)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(PT.text.opacity(0.85))
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(PT.text.opacity(0.07))
                )

            Text(text)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(PT.text)
                .multilineTextAlignment(.leading)

            Spacer()

            switch state {
            case .correct:
                Image(systemName: "checkmark.circle.fill").foregroundColor(PT.success)
            case .wrong:
                Image(systemName: "xmark.circle.fill").foregroundColor(PT.danger)
            case .neutral:
                EmptyView()
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 46)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(fill))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(stroke, lineWidth: isSelected || state != .neutral ? 1.5 : 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Option \(letter), \(text)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private enum AnswerState { case neutral, correct, wrong }

    // MARK: - Scoring and results

    private var scoringCard: some View {
        VStack(spacing: 12) {
            ProgressView().tint(PT.accent)
            Text("Answers locked")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(PT.text)
            Text("Spawne's server is checking your answers. This only takes a moment, and it finishes automatically if you close the app.")
                .font(.system(size: 12))
                .foregroundColor(PT.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .ptCard(radius: 24)
    }

    private func resultCard(_ record: DailyDropRecord) -> some View {
        let key = store.revealedKeys[record.day]
        let base = GamificationRules.baseScore(correctCount: record.correctCount)

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(resultTitle(record))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(record.correctCount > 0 ? PT.success : PT.textSecondary)
                    Text("+\(record.score) SP")
                        .font(.system(size: 34, weight: .heavy))
                        .foregroundColor(PT.text)
                        .contentTransition(.numericText())
                }
                Spacer()
                Text("\(record.correctCount)/\(GamificationRules.questionsPerDrop)")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(PT.highlight)
            }

            VStack(alignment: .leading, spacing: 6) {
                breakdownRow("\(record.correctCount) correct × 40 SP", "\(record.correctCount * GamificationRules.pointsPerCorrect)")
                if record.isPerfect {
                    breakdownRow("Perfect Drop bonus", "+\(GamificationRules.perfectBonus)")
                }
                breakdownRow("Day \(record.streak) streak bonus", "\(multiplierText(record.multiplier)) of \(base)")
                if record.doublePoints {
                    breakdownRow("Double Points", "×2")
                }
                if record.retryQuestion != nil && record.revealed {
                    Label(record.retryCorrect ? "Your Second Chance was right!" : "Your Second Chance was wrong this time.",
                          systemImage: PowerUp.secondChance.icon)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(record.retryCorrect ? PT.success : PT.textSecondary)
                }
                if record.shieldUsed {
                    Label("A Streak Shield saved your streak.", systemImage: "shield.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(PT.highlight)
                }
                if record.streak % GamificationRules.shieldEarnInterval == 0 {
                    Label("Day \(record.streak)! You earned a free Streak Shield.", systemImage: "gift.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(PT.gold)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(PT.text.opacity(0.04)))

            ForEach(Array(questions.enumerated()), id: \.element.id) { index, question in
                answerReview(index: index, question: question, record: record, key: key)
            }

            if record.canRetry {
                secondChancePanel(record)
            } else if record.isRetryPending {
                HStack(spacing: 8) {
                    ProgressView().tint(PT.accent)
                    Text("Checking your Second Chance…")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(PT.textSecondary)
                }
            }

            nextDropCountdown
        }
        .padding(16)
        .ptCard(radius: 24, stroke: PT.accent.opacity(0.35))
    }

    // MARK: Second Chance

    /// The correct answers stay hidden until the player uses a Second Chance or chooses to see them.
    private func secondChancePanel(_ record: DailyDropRecord) -> some View {
        let held = store.held(.secondChance)
        let letters = GamificationRules.answerLetters

        return VStack(alignment: .leading, spacing: 12) {
            if let index = retryQuestion, questions.indices.contains(index) {
                Text("Try question \(index + 1) again")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(PT.text)
                Text(questions[index].prompt)
                    .font(.system(size: 12))
                    .foregroundColor(PT.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                ForEach(questions[index].options.indices, id: \.self) { option in
                    let wasTried = record.answers.indices.contains(index) && record.answers[index] == letters[option]
                    let wasRemoved = store.removedOptions[index]?.contains(letters[option]) == true
                    Button { retryChoice = option } label: {
                        optionRow(letter: letters[option], text: questions[index].options[option],
                                  isSelected: retryChoice == option)
                            .opacity(wasTried || wasRemoved ? 0.3 : 1)
                    }
                    .buttonStyle(.plain)
                    .disabled(wasTried || wasRemoved || store.isUsingPowerUp)
                }

                HStack(spacing: 10) {
                    Button("Cancel") {
                        retryQuestion = nil
                        retryChoice = nil
                    }
                    .buttonStyle(.bordered)
                    .tint(PT.text)
                    .disabled(store.isUsingPowerUp)

                    PTPrimaryButton(title: store.isUsingPowerUp ? "Checking…" : "Use Second Chance") {
                        useSecondChance(question: index)
                    }
                    .disabled(retryChoice == nil || store.isUsingPowerUp)
                    .opacity(retryChoice == nil || store.isUsingPowerUp ? 0.55 : 1)
                }
            } else {
                Label("Second Chance (\(held))", systemImage: PowerUp.secondChance.icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(PT.text)
                Text(held > 0
                     ? "Pick one wrong question and answer it again. The right answers stay hidden until you decide."
                     : "Get a Second Chance in Rewards to answer one wrong question again, or see the answers now.")
                    .font(.system(size: 11))
                    .foregroundColor(PT.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if held > 0 {
                    HStack(spacing: 8) {
                        ForEach(record.correct.indices.filter { !record.correct[$0] }, id: \.self) { index in
                            Button("Retry Q\(index + 1)") {
                                retryChoice = nil
                                withAnimation { retryQuestion = index }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(PT.accent)
                        }
                    }
                    .font(.system(size: 13, weight: .semibold))
                } else {
                    NavigationLink("Open Rewards") { RewardsView() }
                        .font(.system(size: 13, weight: .semibold))
                        .tint(PT.highlight)
                }

                Button("Show answers") { showAnswers() }
                    .font(.system(size: 13, weight: .semibold))
                    .tint(PT.textSecondary)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(PT.highlight.opacity(0.08)))
    }

    private func answerReview(index: Int, question: DailyDropQuestion, record: DailyDropRecord, key: [String]?) -> some View {
        let letters = GamificationRules.answerLetters
        // A Second Chance that was right replaces the first answer.
        let answer = record.retryCorrect && record.retryQuestion == index
            ? record.retryAnswer
            : (record.answers.indices.contains(index) ? record.answers[index] : nil)
        let chosen = answer.flatMap { letters.firstIndex(of: $0) }
        let wasCorrect = record.correct.indices.contains(index) && record.correct[index]
        let correctIndex = key.flatMap { $0.indices.contains(index) ? letters.firstIndex(of: $0[index]) : nil }

        return VStack(alignment: .leading, spacing: 8) {
            Text("\(index + 1). \(question.prompt)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(PT.text)
                .fixedSize(horizontal: false, vertical: true)

            if let chosen {
                optionRow(letter: letters[chosen], text: question.options[chosen], isSelected: true,
                          state: wasCorrect ? .correct : .wrong)
            }
            if !wasCorrect {
                if let correctIndex {
                    Text("Answer: \(question.options[correctIndex])")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(PT.success)
                } else if record.canRetry || record.isRetryPending {
                    Text("Not this one.")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(PT.textSecondary)
                } else {
                    Text("Loading the correct answer…")
                        .font(.system(size: 11))
                        .foregroundColor(PT.textSecondary)
                }
            }
        }
    }

    private func breakdownRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).fontWeight(.bold)
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundColor(PT.textSecondary)
    }

    private func resultTitle(_ record: DailyDropRecord) -> String {
        switch record.correctCount {
        case GamificationRules.questionsPerDrop: return "PERFECT DROP!"
        case 0: return "NO CORRECT ANSWERS · STREAK KEPT"
        default: return "NICE WORK"
        }
    }

    private var nextDropCountdown: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = max(0, GamificationRules.nextDropDate(after: context.date).timeIntervalSince(context.date))
            HStack {
                Image(systemName: "clock")
                Text("Next Drop in \(Duration.seconds(Int(remaining)).formatted(.time(pattern: .hourMinuteSecond)))")
                    .monospacedDigit()
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(PT.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
        }
    }

    // MARK: - Calendar

    private var calendarCard: some View {
        let days = Array((store.today - 27)...store.today)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Last 4 weeks")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(PT.text)
                Spacer()
                Text("\(days.filter { store.history[$0]?.scored == true }.count) of 28 days played")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(PT.textSecondary)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(days, id: \.self) { day in
                    calendarCell(day)
                }
            }

            HStack(spacing: 12) {
                legend(PT.accent.opacity(0.35), "1–2 correct")
                legend(PT.accent, "Perfect")
                Label("Shield", systemImage: "shield.fill")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(PT.textSecondary)
            }
        }
        .padding(16)
        .ptCard(radius: 20)
    }

    private func calendarCell(_ day: Int) -> some View {
        let record = store.history[day]
        let fill: Color = {
            guard let record, record.scored else { return PT.text.opacity(0.04) }
            if record.isPerfect { return PT.accent }
            return record.correctCount > 0 ? PT.accent.opacity(0.35) : PT.text.opacity(0.12)
        }()

        return ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous).fill(fill)
            if day == store.today {
                RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(PT.highlight, lineWidth: 1.5)
            }
            if record?.shieldUsed == true {
                Image(systemName: "shield.fill")
                    .font(.system(size: 8))
                    .foregroundColor(PT.text)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(3)
            }
            Text(Self.dayOfMonth(day))
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(PT.text.opacity(record?.scored == true ? 0.95 : 0.4))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(calendarLabel(day, record: record))
    }

    private func legend(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 10, height: 10)
            Text(title)
        }
        .font(.system(size: 9, weight: .medium))
        .foregroundColor(PT.textSecondary)
    }

    private func calendarLabel(_ day: Int, record: DailyDropRecord?) -> String {
        let date = GamificationRules.date(forDay: day).formatted(.dateTime.weekday(.wide).month().day())
        guard let record, record.scored else { return "\(date), not played" }
        return "\(date), \(record.correctCount) of 3 correct, \(record.score) SP\(record.shieldUsed ? ", shield used" : "")"
    }

    private static func dayOfMonth(_ day: Int) -> String {
        String(GamificationRules.bahrainCalendar.component(.day, from: GamificationRules.date(forDay: day)))
    }

    // MARK: - How it works

    private var rulesCard: some View {
        DisclosureGroup(isExpanded: $showRules) {
            VStack(alignment: .leading, spacing: 8) {
                ruleLine("questionmark.circle", "3 new questions every day. A new Drop unlocks at midnight, Bahrain time.")
                ruleLine("star.fill", "40 SP for each correct answer, plus 30 SP for a perfect 3/3.")
                ruleLine("flame.fill", "Each day in a row adds ×0.2 to your bonus, up to ×2.0 from day 6. Max \(GamificationRules.maximumDailyScore) SP a day, or twice that with Double Points.")
                ruleLine("shield.fill", "A Streak Shield saves your streak if you miss one day. Earn one every 7 streak days, or buy one in Rewards.")
                ruleLine("pawprint.fill", "Your pet starts as an egg, hatches on day 3 and evolves on days 7, 14, 30 and 60. If you miss a day without a shield, it moves to Past pets.")
                ruleLine("gift.fill", "Hints, Second Chances and Double Points come from Rewards. Each one works once.")
                ruleLine("trophy.fill", "Daily goals and achievements pay extra SP. Daily goals start again at midnight.")
                ruleLine("globe", "Questions come from Open Trivia DB (opentdb.com, CC BY-SA 4.0).")
                ruleLine("lock.fill", "Answers are locked and scored by Spawne's server, so every player gets the same fair score.")
            }
            .padding(.top, 10)
        } label: {
            Label("How scoring works", systemImage: "info.circle")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(PT.text)
        }
        .tint(PT.textSecondary)
        .padding(16)
        .ptCard(radius: 20)
    }

    private func ruleLine(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundColor(PT.highlight)
                .frame(width: 16)
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(PT.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Actions

    private func lockIn() {
        guard allAnswered, store.canPlayToday else { return }
        let letters = GamificationRules.answerLetters
        let answers = questions.indices.compactMap { choices[$0].map { letters[$0] } }
        let day = store.today
        let session = store.accountSessionID

        Task {
            do {
                try await store.submitDailyDrop(answers: answers, forDay: day, doublePoints: useDoublePoints)
            } catch {
                guard store.accountSessionID == session, !(error is CancellationError) else { return }
                store.issue = error.localizedDescription
            }
        }
    }

    private func useHint() {
        let question = step
        run { try await store.useHint(on: question) }
    }

    private func useSecondChance(question: Int) {
        guard let choice = retryChoice else { return }
        let answer = GamificationRules.answerLetters[choice]
        run {
            try await store.useSecondChance(question: question, answer: answer)
            retryQuestion = nil
            retryChoice = nil
        }
    }

    private func showAnswers() {
        run { try await store.showAnswers() }
    }

    private func run(_ action: @escaping () async throws -> Void) {
        let session = store.accountSessionID
        Task {
            do {
                try await action()
            } catch {
                guard store.accountSessionID == session, !(error is CancellationError) else { return }
                store.issue = error.localizedDescription
            }
        }
    }

    /// Shows the new stage on the day it is reached, then asks to allow the evening reminder.
    private func celebrateStreak(_ result: DailyDropRecord) {
        let stage = PetStage.stage(forStreak: result.streak)
        if result.streak == stage.firstDay && stage != .egg { evolvedStage = stage }
        Task { await StreakReminderService.shared.requestPermission() }
    }

    // MARK: - Formatting

    private func dayText(_ count: Int) -> String {
        "\(count) \(count == 1 ? "day" : "days")"
    }

    private func multiplierText(_ percent: Int) -> String {
        String(format: "×%.1f", Double(percent) / 100)
    }
}

// MARK: - Celebration

/// A short, lightweight confetti burst drawn with Canvas. Skipped when Reduce Motion is on.
struct ConfettiBurst: View {
    static let duration: Double = 2.6
    let start: Date

    private struct Particle {
        let x: Double
        let speed: Double
        let drift: Double
        let spin: Double
        let size: Double
        let colorIndex: Int
    }

    private static let particles: [Particle] = (0..<70).map { index -> Particle in
        let seed = Double(index)
        func random(_ salt: Double) -> Double {
            let value = sin(seed * 12.9898 + salt * 78.233) * 43758.5453
            return value - floor(value)
        }
        return Particle(
            x: random(1),
            speed: 0.55 + random(2) * 0.6,
            drift: (random(3) - 0.5) * 0.4,
            spin: (random(4) - 0.5) * 14,
            size: 5 + random(5) * 6,
            colorIndex: index % 5
        )
    }

    var body: some View {
        TimelineView(.animation) { context in
            let elapsed = context.date.timeIntervalSince(start)
            let colors = [PT.accent, PT.highlight, PT.gold, PT.flame, Color.white]
            let particles = Self.particles
            Canvas { canvas, size in
                guard elapsed < Self.duration else { return }
                let fade = max(0, 1 - elapsed / Self.duration)
                for particle in particles {
                    let progress = elapsed * particle.speed
                    let x = (particle.x + particle.drift * progress) * size.width
                    let y = -20 + progress * progress * size.height * 0.9 + progress * 60
                    var piece = canvas
                    piece.opacity = fade
                    piece.translateBy(x: x, y: y)
                    piece.rotate(by: .radians(particle.spin * progress))
                    let rect = CGRect(x: -particle.size / 2, y: -particle.size / 4,
                                      width: particle.size, height: particle.size / 2)
                    piece.fill(Path(rect), with: .color(colors[particle.colorIndex]))
                }
            }
        }
    }
}

#Preview {
    NavigationStack { DailyDropView() }
}
