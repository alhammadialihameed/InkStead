// SPDX-License-Identifier: GPL-3.0-or-later

import BackgroundTasks
import Foundation
import Observation
import UserNotifications

/// Task reminders as local notifications (LRN-02, Q-LRN-4). iOS keeps at
/// most 64 pending, so the next 60 are scheduled and the list is topped up
/// when the app opens, after every task change and from a background
/// refresh. "Done" and "Later" act from the notification itself.
@MainActor
@Observable
final class ReminderScheduler: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ReminderScheduler()

    static let category = "inkstead.task"
    /// A task reminder while the app lock is on: no buttons (ReminderPrivacy).
    static let lockedCategory = "inkstead.task.locked"
    static let doneAction = "inkstead.task.done"
    static let laterAction = "inkstead.task.later"
    static let refreshTask = "org.inkstead.app.reminders"
    private static let prefix = "task-"
    private static let limit = 60

    /// Reminders that rang while the app wasn't looked at and are still open.
    var missed: [ReminderEntry] = []
    struct OpenRequest: Equatable {
        var path: String
        var line: Int
        /// Flow 9, Notify A4: the task the reminder was for and when it rang.
        var taskID: String? = nil
        var fireAtMs: Int64? = nil
    }

    /// Flow 9, Notify A3: Inkstead may not notify, so reminders can't ring.
    private(set) var notificationsDenied = false

    /// A reminder tapped in Notification Center: path and line to open.
    var openRequest: OpenRequest?

    /// The open library, for background refreshes and notification actions.
    @ObservationIgnored var libraryProvider: () -> LibraryBackend? = { nil }
    private var center: UNUserNotificationCenter { .current() }

    // MARK: Setup

    /// Called from the app's init: the delegate, the action buttons and the refresh task.
    func install() {
        center.delegate = self
        // Flow 9, Notify A1: Done, and Later as its three times. The
        // system shows the actions of a long press in this order.
        let done = UNNotificationAction(identifier: Self.doneAction, title: KL.tr("Done"), options: [],
                                        icon: UNNotificationActionIcon(systemImageName: "checkmark"))
        let later = ReminderLater.allCases.map { choice in
            UNNotificationAction(identifier: choice.actionIdentifier, title: choice.title, options: [],
                                 icon: UNNotificationActionIcon(systemImageName: "clock"))
        }
        let category = UNNotificationCategory(identifier: Self.category, actions: [done] + later, intentIdentifiers: [],
                                              options: [.customDismissAction])
        let locked = UNNotificationCategory(identifier: Self.lockedCategory, actions: [], intentIdentifiers: [],
                                            options: [.customDismissAction])
        center.setNotificationCategories([category, locked])
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshTask, using: nil) { task in
            guard let refresh = task as? BGAppRefreshTask else { task.setTaskCompleted(success: false); return }
            Task { @MainActor in
                ReminderScheduler.shared.handle(refresh)
            }
        }
    }

    /// Reads whether Inkstead may notify (flow 9, Notify A3).
    func refreshPermission() async {
        let status = await center.notificationSettings().authorizationStatus
        notificationsDenied = status == .denied
    }

    /// Asks once, the first time a task gets a reminder.
    func requestPermission() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .denied: return false
        default:
            var options: UNAuthorizationOptions = [.alert, .sound, .badge]
            if KnowledgeSettings.shared.timeSensitive { options.insert(.timeSensitive) }
            return (try? await center.requestAuthorization(options: options)) ?? false
        }
    }

    // MARK: Scheduling

    /// Replaces the pending task notifications with the next 60. `replacing`: every pending one is
    /// made again, also those already waiting (the app lock changed what they show).
    func reschedule(library: LibraryBackend?, replacing: Bool = false) async {
        guard let library, let knowledge = library.knowledge else { return }
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.prefix) }
        let settings = KnowledgeSettings.shared
        guard settings.remindersOnThisDevice else {
            center.removePendingNotificationRequests(withIdentifiers: pending)
            return
        }
        let now = Date().epochMs
        let (reminders, tasks) = await Task.detached { () -> ([ReminderEntry], [String: TaskEntry]) in
            let reminders = (try? knowledge.reminders(fromMs: now, limit: Self.limit)) ?? []
            let tasks = ((try? knowledge.tasks(TaskQuery())) ?? []).reduce(into: [String: TaskEntry]()) { $0[$1.id] = $1 }
            return (reminders, tasks)
        }.value
        var requests = reminders.map { request(for: $0, task: tasks[$0.taskID]) }
        requests += calendarRequests(knowledge, budget: Self.limit - requests.count)
        requests += summaryRequests(knowledge)
        let wanted = Set(requests.map(\.identifier))
        if !requests.isEmpty, !(await requestPermission()) { return }
        center.removePendingNotificationRequests(withIdentifiers: replacing ? pending : pending.filter { !wanted.contains($0) })
        let existing = replacing ? Set<String>() : Set(pending)
        for request in requests.prefix(Self.limit + 4) where !existing.contains(request.identifier) {
            try? await center.add(request)
        }
        scheduleRefresh()
    }

    private func request(for reminder: ReminderEntry, task: TaskEntry?) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = TaskText.display(reminder.title)
        content.body = task.map { Self.body($0, ringing: reminder.fireAt) } ?? reminder.body
        content.sound = .default
        content.categoryIdentifier = Self.category
        // One stack for all task reminders.
        content.threadIdentifier = Self.category
        content.userInfo = ["taskID": reminder.taskID, "path": reminder.path, "line": reminder.line,
                            "fireAtMs": reminder.fireAtMs]
        if KnowledgeSettings.shared.timeSensitive { content.interruptionLevel = .timeSensitive }
        ReminderPrivacy.apply(to: content, appLockOn: AppLockController.shared.value.on)
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireAt)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        return UNNotificationRequest(identifier: Self.prefix + reminder.id, content: content, trigger: trigger)
    }

    /// "The pendulum. Due today at 16:00" (flow 9, Notify A1): where the
    /// task is, and when it is due seen from the moment it rings.
    static func body(_ task: TaskEntry, ringing: Date, locale: Locale = AppSettings.shared.locale) -> String {
        let place: String
        switch task.source {
        case .todotxt: place = LibraryPath.lastComponent(task.path)
        default: place = LibraryPath.stem(task.path)
        }
        guard let due = task.due else { return place }
        let ringDay = DayString.make(ringing)
        let time = ringing.formatted(Date.FormatStyle(locale: locale).hour().minute())
        if due == ringDay { return KL.tr("\(place). Due today at \(time)") }
        if due < ringDay { return KL.tr("\(place). Was due \(TaskDates.weekdayDate(due, locale: locale))") }
        return KL.tr("\(place). Due \(TaskDates.due(due, today: ringDay, locale: locale))")
    }

    /// calendar.txt entries with a time, `leadMinutes` before they start (LRN-14).
    private func calendarRequests(_ knowledge: KnowledgeBackend, budget: Int) -> [UNNotificationRequest] {
        let settings = KnowledgeSettings.shared
        guard settings.calendarReminders, budget > 0 else { return [] }
        let today = DayString.today
        let days = (try? knowledge.calendarDays(settings.calendarPath, from: today, to: DayString.adding(days: 14, to: today))) ?? []
        var result: [UNNotificationRequest] = []
        for day in days {
            for (index, item) in day.items.enumerated() {
                guard let start = item.start, let at = DayString.reminderDate(day.date + " " + start) else { continue }
                let fire = at.addingTimeInterval(-Double(settings.calendarLeadMinutes) * 60)
                guard fire > Date() else { continue }
                let content = UNMutableNotificationContent()
                content.title = item.text
                content.body = TaskDates.time(day.date + " " + start) + (item.place.map { " · " + $0 } ?? "")
                content.sound = .default
                content.userInfo = ["path": settings.calendarPath, "line": day.line]
                ReminderPrivacy.apply(to: content, appLockOn: AppLockController.shared.value.on)
                let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                result.append(UNNotificationRequest(identifier: Self.prefix + "cal-\(day.date)-\(index)-\(start)", content: content,
                                                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
                if result.count >= budget { return result }
            }
        }
        return result
    }

    /// "Remind me each morning" on saved task views: a summary at 9:00.
    private func summaryRequests(_ knowledge: KnowledgeBackend) -> [UNNotificationRequest] {
        KnowledgeSettings.shared.savedTaskViews.filter(\.morningSummary).prefix(4).map { view in
            let tasks = (try? knowledge.tasks(view.filter)) ?? []
            let today = DayString.today
            let due = tasks.filter { !$0.done && (TasksModel.day($0).map { $0 <= today } ?? false) }.count
            let content = UNMutableNotificationContent()
            content.title = view.name
            content.body = KL.tr("\(due) tasks for today")
            content.userInfo = ["savedView": view.id]
            ReminderPrivacy.apply(to: content, appLockOn: AppLockController.shared.value.on)
            let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 9, minute: 0), repeats: true)
            return UNNotificationRequest(identifier: Self.prefix + "summary-" + view.id, content: content, trigger: trigger)
        }
    }

    // MARK: Background refresh

    func scheduleRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTask)
        request.earliestBeginDate = Date().addingTimeInterval(6 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }

    private func handle(_ task: BGAppRefreshTask) {
        let work = Task { @MainActor in
            await reschedule(library: libraryProvider())
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = { work.cancel() }
    }

    // MARK: Missed reminders

    private let lastSeenKey = "knowledge.reminders.lastSeen"

    /// Reminders between the last time the app was open and now, still not done.
    func checkMissed(library: LibraryBackend?) async {
        guard let knowledge = library?.knowledge else { return }
        let now = Date().epochMs
        let last = Int64(UserDefaults.standard.double(forKey: lastSeenKey))
        UserDefaults.standard.set(Double(now), forKey: lastSeenKey)
        guard last > 0, now - last > 60_000 else { return }
        let found = await Task.detached { () -> [ReminderEntry] in
            let rang = ((try? knowledge.reminders(fromMs: last, limit: 200)) ?? []).filter { $0.fireAtMs < now }
            let open = Set(((try? knowledge.tasks(TaskQuery())) ?? []).filter { !$0.done }.map(\.id))
            // Flow 9, Notify A2: one row per task still open.
            return MissedReminders.group(rang, open: open)
        }.value
        missed = found
    }

    // MARK: UNUserNotificationCenterDelegate

    // The completion handlers are called on the main thread: the async forms
    // of these methods finish on a background thread, and UIKit then stops
    // the app in its snapshot update ("Done" or "Later" on a notification
    // closed the app).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // Focus mode holds Inkstead's own notifications, but not the
        // timer's end signal (LRN-10 step 3).
        let id = notification.request.identifier
        DispatchQueue.main.async {
            let focused = MainActor.assumeIsolated { FocusMode.shared.isActive }
            completionHandler(focused && id != StudyTimer.notificationID ? [.list] : [.banner, .sound, .list])
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let taskID = info["taskID"] as? String
        let path = info["path"] as? String
        let line = info["line"] as? Int ?? 0
        let fireAtMs = (info["fireAtMs"] as? NSNumber)?.int64Value
        let action = response.actionIdentifier
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                ReminderScheduler.shared.respond(action: action, taskID: taskID, path: path, line: line, fireAtMs: fireAtMs)
            }
            completionHandler()
        }
    }

    func respond(action: String, taskID: String?, path: String?, line: Int, fireAtMs: Int64? = nil) {
        let library = libraryProvider()
        switch ReminderPrivacy.step(action: action, appLockOn: AppLockController.shared.value.on) {
        case .nothing:
            // Swiped away: nothing opens, nothing is written.
            return
        case .open:
            // A tap, or Done or Later of a notification shown before the app lock was turned on
            // while it is on: the task opens, behind the lock screen, and nothing is written.
            if let path { openRequest = OpenRequest(path: path, line: line, taskID: taskID, fireAtMs: fireAtMs) }
            return
        case .write:
            break
        }
        switch action {
        case Self.doneAction:
            // Done checks the task in its file, or ticks its box on the page.
            if let taskID, let library { try? NotebookTasks.complete(taskID: taskID, library: library) }
            Task { await reschedule(library: library) }
        case Self.laterAction:
            // Notifications delivered before flow 9 had one Later: an hour.
            later(.hour, taskID: taskID)
        case let id where id.hasPrefix(ReminderLater.actionPrefix):
            if let choice = ReminderLater(rawValue: String(id.dropFirst(ReminderLater.actionPrefix.count))) {
                later(choice, taskID: taskID)
            }
        case UNNotificationDefaultActionIdentifier:
            if let path { openRequest = OpenRequest(path: path, line: line, taskID: taskID, fireAtMs: fireAtMs) }
        default:
            break
        }
    }

    /// Later: the new time goes into the task's file, so every device follows.
    func later(_ choice: ReminderLater, taskID: String?, now: Date = Date()) {
        let library = libraryProvider()
        if let taskID {
            try? library?.knowledge?.snoozeTask(taskID, untilMs: choice.date(from: now).epochMs)
        }
        Task { await reschedule(library: library) }
    }
}

/// What a reminder shows and offers while the app lock is on (UI-26, security review): no task
/// text where the lock screen shows it, and no Done or Later that writes without unlocking; a tap
/// opens the task after the unlock. The same as Android and HarmonyOS.
enum ReminderPrivacy {
    static func apply(to content: UNMutableNotificationContent, appLockOn: Bool) {
        guard appLockOn else { return }
        content.title = KL.tr("Reminder")
        content.subtitle = ""
        content.body = ""
        if content.categoryIdentifier == ReminderScheduler.category {
            content.categoryIdentifier = ReminderScheduler.lockedCategory
        }
    }

    /// Whether a notification's buttons may write (check off, move a task).
    static func writes(appLockOn: Bool) -> Bool { !appLockOn }

    /// What a response to a reminder does.
    enum Step: Equatable {
        /// Nothing: the notification was swiped away.
        case nothing
        /// Opens the task (behind the lock screen while the app lock is on).
        case open
        /// Done or Later, written to the task.
        case write
    }

    static func step(action: String, appLockOn: Bool) -> Step {
        switch action {
        case UNNotificationDismissActionIdentifier: appLockOn ? .open : .nothing // as before the review
        case UNNotificationDefaultActionIdentifier: .open
        default: writes(appLockOn: appLockOn) ? .write : .open
        }
    }
}

