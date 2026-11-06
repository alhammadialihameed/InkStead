// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UserNotifications

/// "Tell me when sync stops" (flow 7, Sync and devices › Options): a local
/// notification after a day offline with changes that were not sent. It is
/// planned from the status the app already has: while changes wait, one
/// notification is kept for a day after the last sync; once everything is
/// sent, or the option is off, it is taken back. Kept on this device.
@MainActor
enum SyncStopAlert {
    static let key = "sync.notifyWhenStopped"
    static let identifier = "inkstead.sync.stopped"
    /// How long changes may wait before the notification.
    static let delay: TimeInterval = 24 * 60 * 60

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set {
            UserDefaults.standard.set(newValue, forKey: key)
            if !newValue { cancel() }
        }
    }

    /// When the notification should come for this status, nil for none.
    /// Never in the past: a day already gone shows a minute from now.
    nonisolated static func fireDate(for info: SyncInfo, enabled: Bool, now: Date = .now) -> Date? {
        guard enabled, info.isEnabled, info.pending > 0 else { return nil }
        let due = (info.lastSynced ?? now).addingTimeInterval(delay)
        return max(due, now.addingTimeInterval(60))
    }

    /// The status changed: keep the one notification in step with it.
    static func update(_ info: SyncInfo) {
        guard let date = fireDate(for: info, enabled: isEnabled) else {
            cancel()
            return
        }
        // The same moment as before needs no new request.
        guard date != planned else { return }
        planned = date
        let content = UNMutableNotificationContent()
        content.title = L10n.tr("Sync has stopped")
        content.body = info.pending == 1
            ? L10n.tr("1 change has not reached your other devices for a day.")
            : L10n.tr("\(info.pending) changes have not reached your other devices for a day.")
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(60, date.timeIntervalSinceNow), repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    /// Turning the option on asks for permission; without it the switch stays off.
    static func enable() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let allowed: Bool
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: allowed = true
        case .denied: allowed = false
        default: allowed = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        }
        isEnabled = allowed
        return allowed
    }

    private static var planned: Date?

    private static func cancel() {
        planned = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}
