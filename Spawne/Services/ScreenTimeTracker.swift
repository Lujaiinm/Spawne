import Foundation
import FirebaseFirestore
import FirebaseAuth
import SwiftUI
import Combine

@MainActor
final class ScreenTimeTracker: ObservableObject {

    static let shared = ScreenTimeTracker()

    @Published private(set) var todaySeconds: Int = 0
    @Published private(set) var dailyLimitHours: Double = 3.0
    @Published private(set) var guardianEnabled: Bool = true

    @Published private(set) var breakIntervalMinutes: Int = 60
    @Published private(set) var quietHoursEnabled: Bool = false
    @Published private(set) var quietHoursStartMinute: Int = 22 * 60
    @Published private(set) var quietHoursEndMinute: Int = 8 * 60
    @Published private(set) var snoozeMinutes: Int = 15

    @Published private(set) var hasReachedLimit = false
    @Published private(set) var isTracking = false
    @Published private(set) var loadError: String?

    private let db = Firestore.firestore()
    private let timeZone = TimeZone(identifier: "Asia/Bahrain")!

    private var trackingTask: Task<Void, Never>?
    private var flushTask: Task<Void, Never>?

    private var pendingByDay: [String: Int] = [:]

    private var currentDayKey: String?
    private var currentUserID: String?
    private var hasLoadedToday = false
    private var warningWasTriggered = false
    private var limitAlertWasTriggered = false

    // Stored locally. Never write this field into screenTime documents.
    private var nextBreakReminderAtSeconds: Int?

    private let warningThreshold = 0.80

    private init() {}

    // MARK: - Date

    private var bahrainCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    private var todayKey: String {
        let formatter = DateFormatter()
        formatter.calendar = bahrainCalendar
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    private var dailyLimitSeconds: Int {
        Int(dailyLimitHours * 3600)
    }

    // MARK: - Display

    var formattedUsage: String {
        formatDuration(todaySeconds)
    }

    var formattedLimit: String {
        formatDuration(dailyLimitSeconds)
    }

    var remainingSeconds: Int {
        max(dailyLimitSeconds - todaySeconds, 0)
    }

    var formattedRemaining: String {
        formatDuration(remainingSeconds)
    }

    var progress: Double {
        guard dailyLimitSeconds > 0 else { return 0 }
        return min(Double(todaySeconds) / Double(dailyLimitSeconds), 1)
    }

    private func formatDuration(_ seconds: Int) -> String {
        let safeSeconds = max(seconds, 0)
        let hours = safeSeconds / 3600
        let minutes = (safeSeconds % 3600) / 60

        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }

        return "\(minutes)m"
    }

    // MARK: - Start

    func startTracking() async {
        guard !isTracking else { return }

        do {
            try await loadSettingsAndToday()

            guard AuthService.shared.currentUserId == currentUserID else {
                return
            }

            loadError = nil
            isTracking = true
            startTimer()
        } catch {
            loadError = "Couldn't load screen-time data."
            print("Screen-Time load error: \(error.localizedDescription)")
        }
    }

    // MARK: - Stop

    func stopTracking() {
        guard isTracking || trackingTask != nil else { return }

        isTracking = false
        trackingTask?.cancel()
        trackingTask = nil

        Task {
            await flushPendingTime()
        }
    }

    // MARK: - Timer

    private func startTimer() {
        trackingTask?.cancel()

        trackingTask = Task { [weak self] in
            guard let self else { return }

            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    break
                }

                guard !Task.isCancelled, self.isTracking else {
                    break
                }

                await self.recordOneSecond()
            }
        }
    }

    private func recordOneSecond() async {
        guard isTracking else { return }

        if currentDayKey != todayKey {
            await changeToNewDay()
        }

        guard hasLoadedToday else { return }

        todaySeconds += 1

        let day = currentDayKey ?? todayKey
        pendingByDay[day, default: 0] += 1

        checkDailyLimit()
        checkBreakReminder()

        let pendingTotal = pendingByDay.values.reduce(0, +)

        if pendingTotal >= 15 {
            await flushPendingTime()
        }
    }

    // MARK: - Load

    private func loadSettingsAndToday() async throws {
        let uid = try await AuthService.shared.signInIfNeeded()

        currentUserID = uid

        let userDocument = try await db.collection("users")
            .document(uid)
            .getDocument()

        guard AuthService.shared.currentUserId == uid else { return }

        let userData = userDocument.data() ?? [:]

        if let savedLimit = userData["dailyScreenTimeLimit"] as? NSNumber {
            dailyLimitHours = min(max(savedLimit.doubleValue, 1), 8)
        } else {
            dailyLimitHours = 3.0
        }

        guardianEnabled = userData["guardianEnabled"] as? Bool ?? true

        breakIntervalMinutes = Self.clampedBreakInterval(
            Self.readInt(userData["breakIntervalMinutes"]) ?? 60
        )

        quietHoursEnabled = userData["quietHoursEnabled"] as? Bool ?? false

        quietHoursStartMinute = Self.clampedMinute(
            Self.readInt(userData["quietHoursStartMinute"]) ?? 22 * 60
        )

        quietHoursEndMinute = Self.clampedMinute(
            Self.readInt(userData["quietHoursEndMinute"]) ?? 8 * 60
        )

        snoozeMinutes = Self.clampedSnooze(
            Self.readInt(userData["snoozeMinutes"]) ?? 15
        )

        let day = todayKey
        currentDayKey = day

        let usageDocument = try await db.collection("users")
            .document(uid)
            .collection("screenTime")
            .document(day)
            .getDocument()

        guard AuthService.shared.currentUserId == uid else { return }

        todaySeconds = readSeconds(from: usageDocument.data())

        hasLoadedToday = true
        warningWasTriggered = false
        limitAlertWasTriggered = false

        nextBreakReminderAtSeconds = defaultNextBreakThreshold()

        checkDailyLimit()
        checkBreakReminder()
    }

    private static func readInt(_ value: Any?) -> Int? {
        guard let value else { return nil }
        if let number = value as? NSNumber {
            return number.intValue
        }
        return value as? Int
    }

    private func readSeconds(from data: [String: Any]?) -> Int {
        guard let value = data?["secondsUsed"] else { return 0 }

        if let number = value as? NSNumber {
            return max(number.intValue, 0)
        }

        if let value = value as? Int {
            return max(value, 0)
        }

        return 0
    }

    // MARK: - Day Change

    private func changeToNewDay() async {
        await flushPendingTime()

        todaySeconds = 0
        currentDayKey = todayKey
        hasLoadedToday = false

        warningWasTriggered = false
        limitAlertWasTriggered = false
        nextBreakReminderAtSeconds = nil

        do {
            guard let uid = currentUserID,
                  AuthService.shared.currentUserId == uid else {
                return
            }

            let document = try await db.collection("users")
                .document(uid)
                .collection("screenTime")
                .document(todayKey)
                .getDocument()

            guard AuthService.shared.currentUserId == uid else { return }

            todaySeconds = readSeconds(from: document.data())
            currentDayKey = todayKey
            hasLoadedToday = true

            nextBreakReminderAtSeconds = defaultNextBreakThreshold()

            checkDailyLimit()
            checkBreakReminder()
        } catch {
            loadError = "Couldn't refresh today's screen-time data."
            print("Screen-Time day reset error: \(error.localizedDescription)")
        }
    }

    // MARK: - Save Usage

    private func flushPendingTime() async {
        guard !pendingByDay.isEmpty else { return }

        if let flushTask {
            await flushTask.value

            if !pendingByDay.isEmpty {
                await flushPendingTime()
            }
            return
        }

        let valuesToSave = pendingByDay
        pendingByDay.removeAll()

        let task = Task { @MainActor in
            do {
                guard let uid = currentUserID,
                      AuthService.shared.currentUserId == uid else {
                    throw NSError(
                        domain: "SpawneScreenTime",
                        code: 1,
                        userInfo: [
                            NSLocalizedDescriptionKey:
                                "Account changed before usage could be saved."
                        ]
                    )
                }

                for (day, seconds) in valuesToSave where seconds > 0 {
                    try await db.collection("users")
                        .document(uid)
                        .collection("screenTime")
                        .document(day)
                        .setData([
                            "date": day,
                            "secondsUsed": FieldValue.increment(Int64(seconds)),
                            "updatedAt": FieldValue.serverTimestamp()
                        ], merge: true)
                }

                loadError = nil
            } catch {
                for (day, seconds) in valuesToSave {
                    pendingByDay[day, default: 0] += seconds
                }

                loadError = "Usage couldn't be saved. It will retry."
                print("Screen-Time save error: \(error.localizedDescription)")
            }
        }

        flushTask = task
        await task.value
        flushTask = nil
    }

    // MARK: - Break Reminders

    private static func clampedBreakInterval(_ value: Int) -> Int {
        min(max(value, 15), 180)
    }

    private static func clampedMinute(_ value: Int) -> Int {
        min(max(value, 0), 1439)
    }

    private static func clampedSnooze(_ value: Int) -> Int {
        min(max(value, 5), 60)
    }

    private func isWithinQuietHours(at date: Date = Date()) -> Bool {
        guard quietHoursEnabled else { return false }

        let components = bahrainCalendar.dateComponents(
            [.hour, .minute],
            from: date
        )

        let currentMinute =
            (components.hour ?? 0) * 60 + (components.minute ?? 0)

        let start = quietHoursStartMinute
        let end = quietHoursEndMinute

        guard start != end else { return false }

        if start < end {
            return currentMinute >= start && currentMinute < end
        }

        return currentMinute >= start || currentMinute < end
    }

    private func defaultNextBreakThreshold() -> Int {
        let intervalSeconds = breakIntervalMinutes * 60
        guard intervalSeconds > 0 else { return todaySeconds + 3600 }

        return ((todaySeconds / intervalSeconds) + 1) * intervalSeconds
    }

    private func checkBreakReminder() {
        guard hasLoadedToday,
              guardianEnabled,
              !hasReachedLimit,
              !isWithinQuietHours() else {
            return
        }

        if nextBreakReminderAtSeconds == nil {
            nextBreakReminderAtSeconds =
                todaySeconds + breakIntervalMinutes * 60
        }

        guard let nextBreakReminderAtSeconds,
              todaySeconds >= nextBreakReminderAtSeconds else {
            return
        }

        NotificationCenter.default.post(
            name: .spawneBreakReminder,
            object: nil
        )

        scheduleNextBreakReminder(afterMinutes: breakIntervalMinutes)
    }

    private func scheduleNextBreakReminder(afterMinutes minutes: Int) {
        let safeMinutes = min(max(minutes, 5), 180)

        nextBreakReminderAtSeconds = todaySeconds + safeMinutes * 60
    }

    func snoozeBreakReminder() {
        scheduleNextBreakReminder(afterMinutes: snoozeMinutes)
    }

    // MARK: - Daily Limit

    private func checkDailyLimit() {
        guard hasLoadedToday, guardianEnabled else {
            hasReachedLimit = false
            return
        }

        let reached = todaySeconds >= dailyLimitSeconds
        hasReachedLimit = reached

        let warningPoint = Int(
            Double(dailyLimitSeconds) * warningThreshold
        )

        if todaySeconds >= warningPoint,
           !warningWasTriggered,
           !reached,
           !isWithinQuietHours() {

            warningWasTriggered = true

            NotificationCenter.default.post(
                name: .spawneScreenTimeWarning,
                object: nil
            )
        }

        if reached,
           !limitAlertWasTriggered,
           !isWithinQuietHours() {

            limitAlertWasTriggered = true

            NotificationCenter.default.post(
                name: .spawneScreenTimeLimitReached,
                object: nil
            )
        }
    }

    // MARK: - Update Settings

    // Backward-compatible method for the existing ProfileView.
    func updateSettings(
        dailyLimit: Double,
        enabled: Bool
    ) async {
        await updateSettings(
            dailyLimit: dailyLimit,
            enabled: enabled,
            breakInterval: breakIntervalMinutes,
            quietHoursEnabled: quietHoursEnabled,
            quietStartMinute: quietHoursStartMinute,
            quietEndMinute: quietHoursEndMinute,
            snooze: snoozeMinutes
        )
    }

    func updateSettings(
        dailyLimit: Double,
        enabled: Bool,
        breakInterval: Int,
        quietHoursEnabled: Bool,
        quietStartMinute: Int,
        quietEndMinute: Int,
        snooze: Int
    ) async {

        let safeLimit = min(max(dailyLimit, 1), 8)
        let safeBreakInterval = Self.clampedBreakInterval(breakInterval)
        let safeQuietStart = Self.clampedMinute(quietStartMinute)
        let safeQuietEnd = Self.clampedMinute(quietEndMinute)
        let safeSnooze = Self.clampedSnooze(snooze)

        let intervalChanged =
            safeBreakInterval != breakIntervalMinutes

        do {
            let uid = try await AuthService.shared.signInIfNeeded()

            try await db.collection("users")
                .document(uid)
                .setData([
                    "dailyScreenTimeLimit": safeLimit,
                    "guardianEnabled": enabled,
                    "breakIntervalMinutes": safeBreakInterval,
                    "quietHoursEnabled": quietHoursEnabled,
                    "quietHoursStartMinute": safeQuietStart,
                    "quietHoursEndMinute": safeQuietEnd,
                    "snoozeMinutes": safeSnooze
                ], merge: true)

            guard AuthService.shared.currentUserId == uid else { return }

            currentUserID = uid
            dailyLimitHours = safeLimit
            guardianEnabled = enabled

            breakIntervalMinutes = safeBreakInterval
            self.quietHoursEnabled = quietHoursEnabled
            quietHoursStartMinute = safeQuietStart
            quietHoursEndMinute = safeQuietEnd
            snoozeMinutes = safeSnooze

            loadError = nil

            if intervalChanged || nextBreakReminderAtSeconds == nil {
                nextBreakReminderAtSeconds =
                    todaySeconds + safeBreakInterval * 60
            }

            checkDailyLimit()
            checkBreakReminder()

        } catch {
            loadError = "Couldn't save screen-time settings."
            print("Screen-Time settings error: \(error.localizedDescription)")
        }
    }

    // MARK: - Refresh

    func refresh() async {
        guard let uid = AuthService.shared.currentUserId else { return }

        do {
            if currentUserID != uid || !hasLoadedToday {
                try await loadSettingsAndToday()
                return
            }

            if currentDayKey != todayKey {
                await changeToNewDay()
                return
            }

            let document = try await db.collection("users")
                .document(uid)
                .collection("screenTime")
                .document(todayKey)
                .getDocument()

            guard AuthService.shared.currentUserId == uid else { return }

            let savedSeconds = readSeconds(from: document.data())
            let pendingToday = pendingByDay[todayKey, default: 0]

            todaySeconds = max(
                todaySeconds,
                savedSeconds + pendingToday
            )

            checkDailyLimit()
            checkBreakReminder()

        } catch {
            loadError = "Couldn't refresh screen-time data."
            print("Screen-Time refresh error: \(error.localizedDescription)")
        }
    }

    // MARK: - Account Change

    func resetForAccountChange() {
        stopTracking()

        currentUserID = nil
        currentDayKey = nil

        todaySeconds = 0
        dailyLimitHours = 3.0
        guardianEnabled = true

        breakIntervalMinutes = 60
        quietHoursEnabled = false
        quietHoursStartMinute = 22 * 60
        quietHoursEndMinute = 8 * 60
        snoozeMinutes = 15

        nextBreakReminderAtSeconds = nil

        hasReachedLimit = false
        hasLoadedToday = false
        warningWasTriggered = false
        limitAlertWasTriggered = false
        loadError = nil
    }
}

// MARK: - Notifications

extension Notification.Name {

    static let spawneScreenTimeWarning =
        Notification.Name("spawneScreenTimeWarning")

    static let spawneScreenTimeLimitReached =
        Notification.Name("spawneScreenTimeLimitReached")

    static let spawneBreakReminder =
        Notification.Name("spawneBreakReminder")
}
