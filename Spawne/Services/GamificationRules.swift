import Foundation

/// Pure F7/F8 business rules.
///
/// The same rules are enforced on the server by `firebase/gamification.rules.fragment`.
/// The app uses these functions to show previews and to build the exact values that the
/// server checks. If a number changes here, it must change in the rules file too.
nonisolated enum GamificationRules {

    // MARK: Spawne day

    /// A Spawne day starts at midnight Bahrain time (UTC+3, no daylight saving) for every
    /// player, so the server and all devices agree on which day it is.
    static let dayOffsetSeconds: Int64 = 3 * 60 * 60
    static let secondsPerDay: Int64 = 24 * 60 * 60

    /// Days since 1 January 1970 in Bahrain time. Matches `spawneToday()` in the rules.
    static func dropDay(for date: Date) -> Int {
        let seconds = Int64(floor(date.timeIntervalSince1970)) + dayOffsetSeconds
        return Int(floorDivide(seconds, secondsPerDay))
    }

    /// The moment the next Daily Drop unlocks.
    static func nextDropDate(after date: Date) -> Date {
        let nextDay = Int64(dropDay(for: date) + 1)
        return Date(timeIntervalSince1970: TimeInterval(nextDay * secondsPerDay - dayOffsetSeconds))
    }

    /// Midday of a Spawne day, used only to label calendar cells.
    static func date(forDay day: Int) -> Date {
        Date(timeIntervalSince1970: TimeInterval(Int64(day) * secondsPerDay - dayOffsetSeconds + secondsPerDay / 2))
    }

    static func documentID(forDay day: Int) -> String {
        String(day)
    }

    /// A time of day on a Spawne day, used for the streak reminder.
    static func date(forDay day: Int, minuteOfDay: Int) -> Date {
        Date(timeIntervalSince1970: TimeInterval(Int64(day) * secondsPerDay - dayOffsetSeconds + Int64(minuteOfDay) * 60))
    }

    /// The last six hours before the next Drop, when an unplayed streak is in danger.
    static func isLastHours(at date: Date) -> Bool {
        nextDropDate(after: date).timeIntervalSince(date) <= 6 * 60 * 60
    }

    static let bahrainCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: Int(dayOffsetSeconds)) ?? .gmt
        return calendar
    }()

    private static func floorDivide(_ value: Int64, _ divisor: Int64) -> Int64 {
        let quotient = value / divisor
        return (value % divisor < 0) ? quotient - 1 : quotient
    }

    // MARK: Questions

    static let questionsPerDrop = 3
    /// Number of built-in answer-key documents in `dailyDropKeys` ("0" ... "13").
    /// Days with API questions have their own key, named after the day.
    static let bankSlots = 14
    static let answerLetters = ["A", "B", "C", "D"]

    static func slot(forDay day: Int) -> Int {
        ((day % bankSlots) + bankSlots) % bankSlots
    }

    static func isValidAnswerSet(_ answers: [String]) -> Bool {
        answers.count == questionsPerDrop && answers.allSatisfy { answerLetters.contains($0) }
    }

    // MARK: Scoring

    static let pointsPerCorrect = 40
    static let perfectBonus = 30
    static let multiplierStepPercent = 20
    static let maxMultiplierSteps = 5

    /// 40 SP per correct answer, plus 30 SP for a perfect 3/3.
    static func baseScore(correctCount: Int) -> Int {
        let count = min(max(correctCount, 0), questionsPerDrop)
        return count * pointsPerCorrect + (count == questionsPerDrop ? perfectBonus : 0)
    }

    /// x1.0 on day one, +0.2 for each extra streak day, capped at x2.0 from day six.
    static func multiplierPercent(streak: Int) -> Int {
        100 + multiplierStepPercent * min(max(streak, 1) - 1, maxMultiplierSteps)
    }

    /// Always a whole number: the base score is a multiple of 10 and each step is 20%.
    static func score(correctCount: Int, streak: Int) -> Int {
        baseScore(correctCount: correctCount) * multiplierPercent(streak: streak) / 100
    }

    /// Double Points doubles the finished score. Matches `validPoints` in the rules.
    static func score(correctCount: Int, multiplier: Int, doublePoints: Bool) -> Int {
        baseScore(correctCount: correctCount) * multiplier / 100 * (doublePoints ? 2 : 1)
    }

    static var maximumDailyScore: Int {
        score(correctCount: questionsPerDrop, streak: maxMultiplierSteps + 1)
    }

    // MARK: Streaks and shields

    static let shieldCost = 300
    static let maxShields = 2
    /// A free Streak Shield is earned on every 7th streak day.
    static let shieldEarnInterval = 7

    struct StreakOutcome: Equatable {
        let streak: Int
        let shieldUsed: Bool
        let shieldsAfter: Int
        let shieldEarned: Bool
    }

    /// Mirrors `spawneStreak` and the shield checks in the rules.
    static func streakOutcome(lastDropDay: Int?, previousStreak: Int, shields: Int, day: Int) -> StreakOutcome {
        let previousDay = lastDropDay ?? -100
        let consecutive = previousDay == day - 1
        let shieldUsed = !consecutive && shieldApplies(previousDay: previousDay, previousStreak: previousStreak, shields: shields, day: day)
        let streak = (consecutive || shieldUsed) ? max(previousStreak, 0) + 1 : 1
        let earned = streak % shieldEarnInterval == 0
        let shieldsAfter = min(shields - (shieldUsed ? 1 : 0) + (earned ? 1 : 0), maxShields)
        return StreakOutcome(streak: streak, shieldUsed: shieldUsed, shieldsAfter: shieldsAfter, shieldEarned: earned)
    }

    private static func shieldApplies(previousDay: Int, previousStreak: Int, shields: Int, day: Int) -> Bool {
        previousDay == day - 2 && shields > 0 && previousStreak > 0
    }

    enum StreakState: Equatable {
        case none
        case playedToday
        case continuesToday
        case protectedByShield
    }

    static func streakState(lastDropDay: Int?, recordedStreak: Int, shields: Int, today: Int) -> StreakState {
        guard let lastDropDay, recordedStreak > 0 else { return .none }
        if lastDropDay >= today { return .playedToday }
        if lastDropDay == today - 1 { return .continuesToday }
        if shieldApplies(previousDay: lastDropDay, previousStreak: recordedStreak, shields: shields, day: today) {
            return .protectedByShield
        }
        return .none
    }

    /// The streak a player sees before playing today. A missed day without a shield shows 0.
    static func activeStreak(lastDropDay: Int?, recordedStreak: Int, shields: Int, today: Int) -> Int {
        streakState(lastDropDay: lastDropDay, recordedStreak: recordedStreak, shields: shields, today: today) == .none
            ? 0
            : max(recordedStreak, 0)
    }

    /// The days on which the player should be reminded to play. A Streak Shield covers one
    /// missed day, so with a shield there is a second, final day.
    static func reminderDays(lastDropDay: Int?, recordedStreak: Int, shields: Int, today: Int) -> [Int] {
        let state = streakState(lastDropDay: lastDropDay, recordedStreak: recordedStreak, shields: shields, today: today)
        switch state {
        case .none:
            return []
        case .protectedByShield:
            return [today]
        case .playedToday, .continuesToday:
            let first = (lastDropDay ?? today) + 1
            return shields > 0 ? [first, first + 1] : [first]
        }
    }

    /// One Daily Drop per Spawne day; a later day can never be replaced by an earlier one.
    static func canPlay(lastDropDay: Int?, today: Int) -> Bool {
        guard let lastDropDay else { return true }
        return lastDropDay < today
    }

    // MARK: Rewards

    /// Returns nil when the balance cannot cover the cost.
    static func balanceAfterPurchase(currentPoints: Int, rewardCost: Int) -> Int? {
        guard currentPoints >= 0, rewardCost >= 0, currentPoints >= rewardCost else {
            return nil
        }
        return currentPoints - rewardCost
    }

    /// The free default theme is always available, even for older account documents.
    static func ownsReward(_ rewardID: String, ownedIDs: [String], defaultID: String) -> Bool {
        rewardID == defaultID || ownedIDs.contains(rewardID)
    }
}
