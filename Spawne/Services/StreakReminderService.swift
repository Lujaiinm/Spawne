import Combine
import Foundation
import UserNotifications

/// Evening reminder when a streak is about to end (Feature 7).
///
/// These are local notifications: the phone schedules them itself, so they arrive even
/// when the app is closed, and no push server is needed. Playing the Daily Drop moves the
/// reminder to the next day.
final class StreakReminderService: NSObject, ObservableObject {
    static let shared = StreakReminderService()

    /// 8:00 PM, Bahrain time.
    static let defaultMinute = 20 * 60

    struct Streak: Equatable {
        let days: Int
        let lastDropDay: Int?
        let shields: Int
    }

    private struct Plan: Equatable {
        let day: Int
        let date: Date
        let title: String
        let body: String
    }

    @Published private(set) var isEnabled: Bool
    @Published private(set) var minuteOfDay: Int
    @Published private(set) var isBlockedInSettings = false
    /// Goes up each time the player opens a streak reminder.
    @Published private(set) var openCount = 0

    private static let enabledKey = "spawne.streakReminder.enabled"
    private static let minuteKey = "spawne.streakReminder.minute"
    private nonisolated static let identifierPrefix = "spawne.streak."

    private var hasUnhandledOpen = false
    private var streak: Streak?
    private var scheduled: [Plan]?
    private var task: Task<Void, Never>?

    private override init() {
        let defaults = UserDefaults.standard
        isEnabled = defaults.object(forKey: StreakReminderService.enabledKey) as? Bool ?? true
        minuteOfDay = defaults.object(forKey: StreakReminderService.minuteKey) as? Int
            ?? StreakReminderService.defaultMinute
        super.init()
    }

    /// Called once at launch, so a tapped reminder is received even if the app was closed.
    func activate() {
        UNUserNotificationCenter.current().delegate = self
    }

    // MARK: Settings

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.enabledKey)
        reschedule()
        if enabled { Task { await requestPermission() } }
    }

    func setMinuteOfDay(_ minute: Int) {
        minuteOfDay = min(max(minute, 0), 24 * 60 - 1)
        UserDefaults.standard.set(minuteOfDay, forKey: Self.minuteKey)
        reschedule()
    }

    /// Asked after the first scored Drop, when the player has a streak worth protecting.
    func requestPermission() async {
        guard isEnabled else { return }
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        await refreshPermission()
        scheduled = nil
        reschedule()
    }

    func refreshPermission() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        isBlockedInSettings = status == .denied
    }

    // MARK: Scheduling

    func update(_ streak: Streak) {
        self.streak = streak
        reschedule()
    }

    /// Removes the reminders of an account that signed out on this device.
    func signOut() {
        streak = nil
        openCount = 0
        hasUnhandledOpen = false
        reschedule()
    }

    private func reschedule() {
        let plans = makePlans(now: Date())
        guard plans != scheduled else { return }
        scheduled = plans

        // Wait for the previous change, so an older reminder can never be added after a newer one.
        let previous = task
        previous?.cancel()
        task = Task {
            await previous?.value
            let center = UNUserNotificationCenter.current()
            let old = await center.pendingNotificationRequests().map(\.identifier)
                .filter { $0.hasPrefix(Self.identifierPrefix) }
            center.removePendingNotificationRequests(withIdentifiers: old)
            for plan in plans {
                guard !Task.isCancelled else { return }
                try? await center.add(Self.request(for: plan))
            }
        }
    }

    private func makePlans(now: Date) -> [Plan] {
        guard isEnabled, let streak else { return [] }
        let today = GamificationRules.dropDay(for: now)
        let days = GamificationRules.reminderDays(lastDropDay: streak.lastDropDay, recordedStreak: streak.days,
                                                  shields: streak.shields, today: today)
        let pet = PetStage.stage(forStreak: streak.days).name

        return days.enumerated().compactMap { index, day in
            let date = GamificationRules.date(forDay: day, minuteOfDay: minuteOfDay)
            guard date > now else { return nil }
            // With a shield, the first missed day costs the shield and only the second ends the streak.
            let shieldWillHelp = index == 0 && days.count > 1
            return Plan(
                day: day,
                date: date,
                title: shieldWillHelp ? "Your \(pet) is waiting for you"
                    : "Your \(streak.days)-day streak ends at midnight!",
                body: shieldWillHelp
                    ? "Play today's Daily Drop to keep your \(streak.days)-day streak without using a Streak Shield."
                    : "Your \(pet) is getting sad. Three quick questions will save it."
            )
        }
    }

    private static func request(for plan: Plan) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = plan.title
        content.body = plan.body
        content.sound = .default

        var parts = GamificationRules.bahrainCalendar
            .dateComponents([.year, .month, .day, .hour, .minute], from: plan.date)
        parts.timeZone = GamificationRules.bahrainCalendar.timeZone
        return UNNotificationRequest(
            identifier: "\(identifierPrefix)\(plan.day)",
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        )
    }

    // MARK: Opening a reminder

    fileprivate func reminderOpened() {
        hasUnhandledOpen = true
        openCount += 1
    }

    /// Returns true once for each opened reminder, so the Daily Drop opens only once.
    func takeOpenRequest() -> Bool {
        defer { hasUnhandledOpen = false }
        return hasUnhandledOpen
    }
}

extension StreakReminderService: UNUserNotificationCenterDelegate {
    /// Shows the reminder even while Spawne is open.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let identifier = response.notification.request.identifier
        Task { @MainActor in
            if identifier.hasPrefix(StreakReminderService.identifierPrefix) {
                StreakReminderService.shared.reminderOpened()
            }
        }
        completionHandler()
    }
}
