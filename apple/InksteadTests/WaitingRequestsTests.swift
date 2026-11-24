// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Requests that wait for the app lock's unlock (security review): one slot lost the first of two,
/// and every one when the system ended the app in the meantime.
@MainActor
final class WaitingRequestsTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "WaitingRequestsTests"

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testTwoRequestsBothGetTheirTurn() {
        let queue = WaitingRequests(defaults: defaults, key: "waiting")
        queue.add(.daily)
        queue.add(.openNote("Physics/Pendulum.md"))
        XCTAssertEqual(queue.take(), .daily)
        XCTAssertEqual(queue.take(), .openNote("Physics/Pendulum.md"))
        XCTAssertNil(queue.take())
    }

    func testTheQueueOutlivesTheApp() {
        let first = WaitingRequests(defaults: defaults, key: "waiting")
        first.add(.capture(kind: "task", via: "shortcut"))
        first.add(.record)
        // The system ends the app; it starts again from what is on disk.
        let again = WaitingRequests(defaults: defaults, key: "waiting")
        XCTAssertEqual(again.items, [.capture(kind: "task", via: "shortcut"), .record])
        XCTAssertEqual(again.take(), .capture(kind: "task", via: "shortcut"))
        // What was taken is gone on disk too.
        XCTAssertEqual(WaitingRequests(defaults: defaults, key: "waiting").items, [.record])
    }
}
