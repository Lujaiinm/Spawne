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
                        } else {
                            questionCard
                        }

                        calendarCard
                        rulesCard

                        NavigationLink {
                            AchievementsView()
                        } label: {
                            Label("View achievements", systemImage: "trophy.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(PT.highlight)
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
        .onChange(of: store.today) { _, _ in
            choices = [:]
            step = 0
        }
        .onChange(of: store.latestScoredDay) { _, day in
            guard let day, let result = store.history[day], result.correctCount > 0, !reduceMotion else { return }
            let start = Date()
            confettiStart = start
            Task {
                try? await Task.sleep(for: .seconds(ConfettiBurst.duration))
                if confettiStart == start { confettiStart = nil }
            }
        }
        .sensoryFeedback(.success, trigger: store.latestScoredDay)
        .preferredColorScheme(.dark)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: - Streak

    private var streakCard: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 24))
                    .foregroundColor(PT.flame)
                    .frame(width: 52, height: 52)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(PT.flame.opacity(0.18))
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text("CURRENT STREAK")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.2)
                        .foregroundColor(PT.flame.opacity(0.9))
                    Text(dayText(store.streakCount))
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.white)
                        .contentTransition(.numericText())
                    Text("Best: \(dayText(store.bestStreakCount))")
                        .font(.system(size: 10))
                        .foregroundColor(PT.textSecondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 6) {
                    multiplierBadge
                    shieldBadge
                }
            }

            Text(streakMessage)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(PT.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)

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
            return "You missed yesterday, but a Streak Shield will save your streak when you play today."
        case .none:
            return store.recordedStreak > 0
                ? "Your streak ended. Play today to start a new one. Streak Shields can protect it next time."
                : "Answer today's Drop to start your streak. Every day in a row raises your bonus, up to ×2.0."
        }
    }

    private func streakDay(_ index: Int) -> some View {
        let isComplete = index < min(store.streakCount, 12)
        let isNext = !isComplete && index == min(store.streakCount, 11)

        return ZStack {
            Circle()
                .fill(isComplete ? PT.success.opacity(0.22) : Color.clear)
            Circle()
                .stroke(
                    isComplete ? PT.success.opacity(0.7) : (isNext ? PT.accent : Color.white.opacity(0.15)),
                    lineWidth: isNext ? 1.5 : 1
                )

            if isComplete {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(PT.success)
            } else {
                Text("\(index + 1)")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(isNext ? PT.accent : PT.textSecondary)
            }
        }
        .frame(width: 25, height: 25)
        .accessibilityLabel("Day \(index + 1), \(isComplete ? "completed" : (isNext ? "next" : "not completed"))")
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
                Text(question.category.rawValue)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(PT.highlight)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(PT.highlight.opacity(0.14)))
            }

            progressDots

            Text(question.prompt)
                .font(.system(size: 21, weight: .semibold))
                .foregroundColor(.white)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .id(question.id)
                .transition(.opacity)

            VStack(spacing: 10) {
                ForEach(question.options.indices, id: \.self) { index in
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { choices[step] = index }
                    } label: {
                        optionRow(letter: GamificationRules.answerLetters[index],
                                  text: question.options[index],
                                  isSelected: choices[step] == index)
                    }
                    .buttonStyle(.plain)
                    .disabled(!store.canPlayToday || isBusy)
                }
            }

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
                            .foregroundColor(.white)
                            .frame(width: 48, height: 48)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.07)))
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

    private var progressDots: some View {
        HStack(spacing: 6) {
            ForEach(questions.indices, id: \.self) { index in
                Capsule()
                    .fill(index == step ? PT.accent : (choices[index] != nil ? PT.accent.opacity(0.45) : Color.white.opacity(0.1)))
                    .frame(height: 4)
            }
        }
        .accessibilityHidden(true)
    }

    private var potentialRewardText: String {
        let streak = store.nextStreakOutcome.streak
        return "Up to \(GamificationRules.score(correctCount: GamificationRules.questionsPerDrop, streak: streak)) SP today: 40 SP per correct answer, +30 for 3/3, \(multiplierText(GamificationRules.multiplierPercent(streak: streak))) streak bonus."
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
            fill = isSelected ? PT.accent.opacity(0.18) : Color.white.opacity(0.02)
            stroke = isSelected ? PT.accent : PT.stroke
        }

        return HStack(spacing: 12) {
            Text(letter)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white.opacity(0.85))
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(0.07))
                )

            Text(text)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.white)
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
                .foregroundColor(.white)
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
                        .foregroundColor(.white)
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
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.04)))

            ForEach(Array(questions.enumerated()), id: \.element.id) { index, question in
                answerReview(index: index, question: question, record: record, key: key)
            }

            nextDropCountdown
        }
        .padding(16)
        .ptCard(radius: 24, stroke: PT.accent.opacity(0.35))
    }

    private func answerReview(index: Int, question: DailyDropQuestion, record: DailyDropRecord, key: [String]?) -> some View {
        let letters = GamificationRules.answerLetters
        let chosen = record.answers.indices.contains(index) ? letters.firstIndex(of: record.answers[index]) : nil
        let wasCorrect = record.correct.indices.contains(index) && record.correct[index]
        let correctIndex = key.flatMap { $0.indices.contains(index) ? letters.firstIndex(of: $0[index]) : nil }

        return VStack(alignment: .leading, spacing: 8) {
            Text("\(index + 1). \(question.prompt)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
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
                    .foregroundColor(.white)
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
            guard let record, record.scored else { return Color.white.opacity(0.04) }
            if record.isPerfect { return PT.accent }
            return record.correctCount > 0 ? PT.accent.opacity(0.35) : Color.white.opacity(0.12)
        }()

        return ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous).fill(fill)
            if day == store.today {
                RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(PT.highlight, lineWidth: 1.5)
            }
            if record?.shieldUsed == true {
                Image(systemName: "shield.fill")
                    .font(.system(size: 8))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(3)
            }
            Text(Self.dayOfMonth(day))
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(.white.opacity(record?.scored == true ? 0.95 : 0.4))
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

    private static let bahrainCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Bahrain") ?? TimeZone(secondsFromGMT: 3 * 3600)!
        return calendar
    }()

    private static func dayOfMonth(_ day: Int) -> String {
        String(bahrainCalendar.component(.day, from: GamificationRules.date(forDay: day)))
    }

    // MARK: - How it works

    private var rulesCard: some View {
        DisclosureGroup(isExpanded: $showRules) {
            VStack(alignment: .leading, spacing: 8) {
                ruleLine("questionmark.circle", "3 new questions every day. A new Drop unlocks at midnight, Bahrain time.")
                ruleLine("star.fill", "40 SP for each correct answer, plus 30 SP for a perfect 3/3.")
                ruleLine("flame.fill", "Each day in a row adds ×0.2 to your bonus, up to ×2.0 from day 6. Max \(GamificationRules.maximumDailyScore) SP a day.")
                ruleLine("shield.fill", "A Streak Shield saves your streak if you miss one day. Earn one every 7 streak days, or buy one in Rewards.")
                ruleLine("lock.fill", "Answers are locked and scored by Spawne's server, so every player gets the same fair score.")
            }
            .padding(.top, 10)
        } label: {
            Label("How scoring works", systemImage: "info.circle")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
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
                try await store.submitDailyDrop(answers: answers, forDay: day)
            } catch {
                guard store.accountSessionID == session, !(error is CancellationError) else { return }
                store.issue = error.localizedDescription
            }
        }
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
