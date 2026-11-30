// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Security review of ORG-20: Siri's "Add to a note" reads the real lock, also in the background.
final class AppLockNowTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 10_000)

    private func lock(_ on: Bool, after: Int) -> AppLockValue {
        AppLockValue(on: on, afterMinutes: after, quickCapture: true)
    }

    func testInTheBackgroundTheLockThatWillShowCountsAlready() {
        // Unlocked, then left two minutes ago with "lock after 1 minute": locked for Siri already.
        XCTAssertTrue(AppLockRules.lockedNow(lock(true, after: 1), isLocked: false, leftAt: now.addingTimeInterval(-120), now: now))
        // Left only half a minute ago: not yet.
        XCTAssertFalse(AppLockRules.lockedNow(lock(true, after: 1), isLocked: false, leftAt: now.addingTimeInterval(-30), now: now))
        // "Lock after 0": locked as soon as it left.
        XCTAssertTrue(AppLockRules.lockedNow(lock(true, after: 0), isLocked: false, leftAt: now.addingTimeInterval(-1), now: now))
        // The lock off: never.
        XCTAssertFalse(AppLockRules.lockedNow(lock(false, after: 0), isLocked: false, leftAt: now.addingTimeInterval(-600), now: now))
    }

    func testInTheForegroundTheLockScreenDecides() {
        XCTAssertTrue(AppLockRules.lockedNow(lock(true, after: 5), isLocked: true, leftAt: nil, now: now))
        XCTAssertFalse(AppLockRules.lockedNow(lock(true, after: 5), isLocked: false, leftAt: nil, now: now))
    }
}

/// Security review of ORG-20: an inkstead:// link on iPad and iPhone carries nothing to write. Notes
/// are written from Siri and Shortcuts (App Intents) only, which the person set up or asked for.
@MainActor
final class LinkWritesNothingTests: XCTestCase {
    func testAssistantLinksAreNotFollowed() {
        let actions = KnowledgeActions.shared
        for link in ["inkstead://assistant/add?path=Diary.md&text=x", "inkstead://assistant/new?text=x",
                     "inkstead://assistant/task?text=x", "inkstead://assistant/record"] {
            XCTAssertFalse(actions.handle(URL(string: link)!), link)
        }
        // The links it follows carry no text: a blank quick note, today's note, the task list.
        XCTAssertTrue(actions.handle(URL(string: "inkstead://capture?kind=note&via=widget")!))
        XCTAssertEqual(actions.request, .capture(kind: "note", via: "widget"))
        actions.request = nil
    }
}

/// Security review of M9: inkstead://daily wrote today's note while the app lock was on, and a
/// capture from the background (before the lock screen showed) ran by the unlocked rules.
@MainActor
final class KnowledgeLockGateTests: XCTestCase {
    func testTheDailyNoteWaitsForTheUnlock() {
        XCTAssertEqual(KnowledgeLockGate.step(for: .daily, lockedNow: true, capturesWhileLocked: true), .waitForUnlock)
        XCTAssertEqual(KnowledgeLockGate.step(for: .daily, lockedNow: false, capturesWhileLocked: true), .run)
    }

    func testALinkToAnItemWaitsForTheUnlock() {
        let link = KnowledgeActions.Request.openItem(ItemLink.Target(path: "a.md", line: 3), window: nil)
        for captures in [true, false] {
            XCTAssertEqual(KnowledgeLockGate.step(for: link, lockedNow: true, capturesWhileLocked: captures), .waitForUnlock)
            XCTAssertEqual(KnowledgeLockGate.step(for: link, lockedNow: false, capturesWhileLocked: captures), .run)
        }
    }

    func testACaptureFollowsTheLockedRules() {
        let capture = KnowledgeActions.Request.capture(kind: "task", via: "shortcut")
        XCTAssertEqual(KnowledgeLockGate.step(for: capture, lockedNow: true, capturesWhileLocked: true), .captureLocked)
        XCTAssertEqual(KnowledgeLockGate.step(for: capture, lockedNow: true, capturesWhileLocked: false), .waitForUnlock)
        XCTAssertEqual(KnowledgeLockGate.step(for: capture, lockedNow: false, capturesWhileLocked: false), .run)
    }
}
