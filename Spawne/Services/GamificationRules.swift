import Foundation

/// Pure F7/F8 business rules. Dates are local Gregorian calendar days, not
/// 24-hour intervals, so midnight and daylight-saving transitions are handled correctly.
nonisolated enum GamificationRules {
    static let answerOptions = ["Bind", "Haven", "Split", "Ascent"]
    static let correctAnswerIndex = 1
    static let dailyAward = 50

    static func dayKey(for date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d",
                      components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }

    static func yesterdayKey(for date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return dayKey(for: calendar.date(byAdding: .day, value: -1, to: date) ?? date,
                      timeZone: timeZone)
    }

    /// Reject duplicate claims and claims for a date earlier than the last recorded day.
    static func canPlay(lastPlayed: String?, today: String) -> Bool {
        guard let lastPlayed else { return true }
        return lastPlayed < today
    }

    static func nextStreakCount(
        currentStreak: Int,
        lastStreakDate: String?,
        today: String,
        yesterday: String
    ) -> Int {
        if lastStreakDate == today {
            return max(0, currentStreak)
        }

        if lastStreakDate == yesterday {
            return max(0, currentStreak) + 1
        }

        return 1
    }

    /// A missed day breaks the active streak even before the next answer arrives.
    static func activeStreakCount(
        recordedStreak: Int,
        lastStreakDate: String?,
        today: String,
        yesterday: String
    ) -> Int {
        guard lastStreakDate == today || lastStreakDate == yesterday else { return 0 }
        return max(0, recordedStreak)
    }

    static func isCorrectAnswer(_ selectedAnswer: Int) -> Bool? {
        guard answerOptions.indices.contains(selectedAnswer) else { return nil }
        return selectedAnswer == correctAnswerIndex
    }

    static func pointsAfterDailyDrop(currentPoints: Int, answerWasCorrect: Bool) -> Int {
        max(0, currentPoints) + (answerWasCorrect ? dailyAward : 0)
    }

    /// Returns nil when the balance cannot cover the reward cost.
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
