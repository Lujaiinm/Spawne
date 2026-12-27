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
    @Published private(set) var hasReachedLimit = false
    @Published private(set) var isTracking = false
    @Published private(set) var loadError: String?

    private let db = Firestore.firestore()
    private let timeZone = TimeZone(identifier: "Asia/Bahrain")!

    private var trackingTask: Task<Void, Never>?
    private var flushTask: Task<Void, Never>?

    // Keep pending time separated by day so a midnight reset
    // never saves yesterday's seconds into today's document.
    private var pendingByDay: [String: Int] = [:]

    private var currentDayKey: String?
    private var currentUserID: String?
    private var hasLoadedToday = false
    private var warningWasTriggered = false
    private var limitAlertWasTriggered = false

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

        if let savedEnabled = userData["guardianEnabled"] as? Bool {
            guardianEnabled = savedEnabled
        } else {
            guardianEnabled = true
        }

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

        checkDailyLimit()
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

            checkDailyLimit()
        } catch {
            loadError = "Couldn't refresh today's screen-time data."
            print("Screen-Time day reset error: \(error.localizedDescription)")
        }
    }

    // MARK: - Save Usage

    private func flushPendingTime() async {
        guard !pendingByDay.isEmpty else { return }

        // Prevent two simultaneous saves from sending the same seconds.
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
                            NSLocalizedDescriptionKey: "Account changed before usage could be saved."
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

    // MARK: - Daily Limit

    private func checkDailyLimit() {
        guard hasLoadedToday, guardianEnabled else {
            hasReachedLimit = false
            return
        }

        let reached = todaySeconds >= dailyLimitSeconds
        hasReachedLimit = reached

        let warningPoint = Int(Double(dailyLimitSeconds) * warningThreshold)

        if todaySeconds >= warningPoint,
           !warningWasTriggered,
           !reached {
            warningWasTriggered = true

            NotificationCenter.default.post(
                name: .spawneScreenTimeWarning,
                object: nil
            )
        }

        if reached && !limitAlertWasTriggered {
            limitAlertWasTriggered = true

            NotificationCenter.default.post(
                name: .spawneScreenTimeLimitReached,
                object: nil
            )
        }
    }

    // MARK: - Update Settings

    func updateSettings(
        dailyLimit: Double,
        enabled: Bool
    ) async {
        let safeLimit = min(max(dailyLimit, 1), 8)

        do {
            let uid = try await AuthService.shared.signInIfNeeded()

            try await db.collection("users")
                .document(uid)
                .setData([
                    "dailyScreenTimeLimit": safeLimit,
                    "guardianEnabled": enabled
                ], merge: true)

            guard AuthService.shared.currentUserId == uid else { return }

            currentUserID = uid
            dailyLimitHours = safeLimit
            guardianEnabled = enabled
            loadError = nil

            checkDailyLimit()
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

            // Keep locally counted seconds; Firestore may not yet include
            // the latest pending seconds.
            let savedSeconds = readSeconds(from: document.data())
            let pendingToday = pendingByDay[todayKey, default: 0]

            todaySeconds = max(todaySeconds, savedSeconds + pendingToday)
            checkDailyLimit()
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
        hasReachedLimit = false
        hasLoadedToday = false
        warningWasTriggered = false
        limitAlertWasTriggered = false
        loadError = nil
    }
}

extension Notification.Name {
    static let spawneScreenTimeWarning =
        Notification.Name("spawneScreenTimeWarning")

    static let spawneScreenTimeLimitReached =
        Notification.Name("spawneScreenTimeLimitReached")
}
