import Foundation

/// Pure business rules for streak progression and the Spawne Points balance.
/// Kept separate from Firebase so the rules can be tested without a network connection.
nonisolated enum GamificationRules {
    static func nextStreakCount(
        currentStreak: Int,
        lastStreakDate: String?,
        today: String,
        yesterday: String
    ) -> Int {
        if lastStreakDate == today {
            return currentStreak
        }

        if lastStreakDate == yesterday {
            return currentStreak + 1
        }

        return 1
    }

    static func pointsAfterDailyDrop(currentPoints: Int, answerWasCorrect: Bool) -> Int {
        currentPoints + (answerWasCorrect ? 50 : 0)
    }

    /// Returns nil when the balance cannot cover the reward cost.
    static func balanceAfterPurchase(currentPoints: Int, rewardCost: Int) -> Int? {
        guard currentPoints >= 0, rewardCost >= 0, currentPoints >= rewardCost else {
            return nil
        }
        return currentPoints - rewardCost
    }
}
