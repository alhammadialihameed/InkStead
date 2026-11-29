// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Flow 7 kept rows: the recent notices kept for Diagnostics, and the device kinds on the details page.
@MainActor
final class KeptSyncTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "KeptSyncTests"

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    func testNoticesAreKeptNewestFirstForThirtyDays() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        SyncNoticeLog.record("stopped", title: "Sync stopped", detail: "Drive didn't answer",
                             now: now.addingTimeInterval(-40 * 24 * 3600), defaults: defaults)
        SyncNoticeLog.record("join", title: "Lab iPhone asked to join", detail: "ios", now: now.addingTimeInterval(-3600 * 5), defaults: defaults)
        SyncNoticeLog.record("handoff", title: "Continue where you left off", detail: "Lab on iPad", now: now, defaults: defaults)
        let recent = SyncNoticeLog.recent(now: now, defaults: defaults)
        XCTAssertEqual(recent.map(\.kind), ["handoff", "join"], "newest first, the 40-day-old one gone")
    }

    func testTheSameNoticeWithinAnHourIsKeptOnce() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        SyncNoticeLog.record("join", title: "Lab iPhone asked to join", detail: "", now: now, defaults: defaults)
        SyncNoticeLog.record("join", title: "Lab iPhone asked to join", detail: "", now: now.addingTimeInterval(600), defaults: defaults)
        SyncNoticeLog.record("join", title: "Lab iPhone asked to join", detail: "", now: now.addingTimeInterval(7200), defaults: defaults)
        XCTAssertEqual(SyncNoticeLog.recent(now: now.addingTimeInterval(7200), defaults: defaults).count, 2)
    }

    func testDeviceKindsInWords() {
        XCTAssertEqual(SyncDeviceDetail.kind("ipados"), "iPad")
        XCTAssertEqual(SyncDeviceDetail.kind("android"), "Android")
        XCTAssertEqual(SyncDeviceDetail.kind("harmonyos"), "HarmonyOS")
    }
}
