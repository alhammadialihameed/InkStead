// SPDX-License-Identifier: GPL-3.0-or-later

import UserNotifications
import XCTest
@testable import Inkstead

/// Reminders while the app lock is on (UI-26, security review): no task text, and no buttons
/// that write.
@MainActor
final class ReminderPrivacyTests: XCTestCase {
    private func content() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "Ask Dr. Lewis about air drag"
        content.body = "Physics. Due today at 16:00"
        content.categoryIdentifier = ReminderScheduler.category
        return content
    }

    func testWhileTheAppLockIsOnAReminderShowsNoTaskAndHasNoButtons() {
        let locked = content()
        ReminderPrivacy.apply(to: locked, appLockOn: true)
        XCTAssertFalse(locked.title.contains("Lewis"))
        XCTAssertEqual(locked.body, "")
        XCTAssertEqual(locked.categoryIdentifier, ReminderScheduler.lockedCategory)
        XCTAssertFalse(ReminderPrivacy.writes(appLockOn: true))
    }

    func testWithoutTheAppLockAReminderIsAsItWas() {
        let open = content()
        ReminderPrivacy.apply(to: open, appLockOn: false)
        XCTAssertEqual(open.title, "Ask Dr. Lewis about air drag")
        XCTAssertEqual(open.categoryIdentifier, ReminderScheduler.category)
        XCTAssertTrue(ReminderPrivacy.writes(appLockOn: false))
    }

    /// Review of #545: a reminder swiped away (the locked category has `.customDismissAction`)
    /// opened the task later. It does nothing, with the lock on or off.
    func testASwipedAwayReminderDoesNothing() {
        XCTAssertEqual(ReminderPrivacy.step(action: UNNotificationDismissActionIdentifier, appLockOn: true), .nothing)
        XCTAssertEqual(ReminderPrivacy.step(action: UNNotificationDismissActionIdentifier, appLockOn: false), .nothing)
        // A tap opens it; Done writes only without the lock.
        XCTAssertEqual(ReminderPrivacy.step(action: UNNotificationDefaultActionIdentifier, appLockOn: true), .open)
        XCTAssertEqual(ReminderPrivacy.step(action: ReminderScheduler.doneAction, appLockOn: true), .open)
        XCTAssertEqual(ReminderPrivacy.step(action: ReminderScheduler.doneAction, appLockOn: false), .write)
    }
}

