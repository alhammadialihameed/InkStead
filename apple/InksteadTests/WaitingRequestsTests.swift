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

    /// Review of #546: a request waits 10 minutes at most, "Start a recording" 2, so an old
    /// Siri request never turns the microphone on days later.
    func testOldRequestsAreDroppedAndARecordingOnlyWhileFresh() {
        let queue = WaitingRequests(defaults: defaults, key: "waiting")
        let start = Date(timeIntervalSince1970: 1_000_000)
        queue.add(.record, now: start)
        queue.add(.openNote("Physics/Pendulum.md"), now: start)
        // Three minutes later: the recording is too old, the note still opens.
        XCTAssertEqual(queue.take(now: start.addingTimeInterval(3 * 60)), .openNote("Physics/Pendulum.md"))
        XCTAssertNil(queue.take(now: start.addingTimeInterval(3 * 60)))
        // Days later nothing is handed on, and nothing stays on disk.
        queue.add(.daily, now: start)
        XCTAssertNil(queue.take(now: start.addingTimeInterval(3 * 24 * 3600)))
        XCTAssertEqual(WaitingRequests(defaults: defaults, key: "waiting").items, [])
        // A fresh recording still starts.
        queue.add(.record, now: start)
        XCTAssertEqual(queue.take(now: start.addingTimeInterval(60)), .record)
    }

    /// Review of #546: the queue emptied in one pass (each handler hands on the next at once), so
    /// each request's screen replaced the one before it. One request per turn of the main queue.
    func testRequestsAreHandedOnOneTurnAtATime() {
        let queue = WaitingRequests(defaults: defaults, key: "waiting")
        queue.lockedNow = { false }
        var delivered: [WaitingRequest] = []
        queue.deliver = { request in
            delivered.append(request)
            // As the app's handlers do once a request is handled.
            queue.handOn()
        }
        queue.add(.daily)
        queue.add(.openNote("Physics/Pendulum.md"))
        queue.handOn()
        XCTAssertEqual(delivered, [], "handed on in the same pass")
        let first = expectation(description: "first turn")
        DispatchQueue.main.async { first.fulfill() }
        wait(for: [first], timeout: 2)
        XCTAssertEqual(delivered, [.daily], "more than one request in one turn")
        let second = expectation(description: "second turn")
        DispatchQueue.main.async { second.fulfill() }
        wait(for: [second], timeout: 2)
        XCTAssertEqual(delivered, [.daily, .openNote("Physics/Pendulum.md")])
    }

    /// While the lock is on nothing is handed on, and the request keeps waiting.
    func testNothingIsHandedOnWhileLocked() {
        let queue = WaitingRequests(defaults: defaults, key: "waiting")
        queue.lockedNow = { true }
        var delivered: [WaitingRequest] = []
        queue.deliver = { delivered.append($0) }
        queue.add(.daily)
        queue.handOn()
        let turn = expectation(description: "turn")
        DispatchQueue.main.async { turn.fulfill() }
        wait(for: [turn], timeout: 2)
        XCTAssertEqual(delivered, [])
        XCTAssertEqual(queue.items, [.daily])
    }

    /// Review of #992: the page and line were lost while a link waited.
    func testALinkKeepsItsPageLineAndWindowOnDisk() {
        let link = WaitingRequest.openItem(ItemLink.Target(path: "Physics/Pendulum.md", pageID: "2", line: 7), window: "w-2")
        WaitingRequests(defaults: defaults, key: "waiting").add(link)
        XCTAssertEqual(WaitingRequests(defaults: defaults, key: "waiting").take(), link)
    }

    /// What was saved before links had their own request is still read.
    func testRequestsSavedBeforeLinksStillDecode() {
        let saved = """
        [{"request":{"openNote":{"_0":"Physics/Pendulum.md"}},"at":1000},
         {"request":{"capture":{"kind":"task","via":"shortcut"}},"at":1000},{"request":{"daily":{}},"at":1000}]
        """
        defaults.set(Data(saved.utf8), forKey: "waiting")
        XCTAssertEqual(WaitingRequests(defaults: defaults, key: "waiting").items,
                       [.openNote("Physics/Pendulum.md"), .capture(kind: "task", via: "shortcut"), .daily])
    }

    /// Review of #992: any app can send links, so only the newest one waits, and the queue has a limit.
    func testOnlyTheNewestLinkWaitsAndTheQueueHasALimit() {
        let queue = WaitingRequests(defaults: defaults, key: "waiting")
        queue.add(.openItem(ItemLink.Target(path: "a.md"), window: nil))
        queue.add(.daily)
        queue.add(.openItem(ItemLink.Target(path: "b.md"), window: nil))
        XCTAssertEqual(queue.items, [.daily, .openItem(ItemLink.Target(path: "b.md"), window: nil)])
        for n in 0..<(WaitingRequests.maxCount + 5) { queue.add(.capture(kind: "note", via: "\(n)")) }
        XCTAssertEqual(queue.items.count, WaitingRequests.maxCount)
        XCTAssertEqual(queue.items.last, .capture(kind: "note", via: "\(WaitingRequests.maxCount + 4)"))
    }
}
