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
        queue.ready = { true }
        var delivered: [WaitingRequest] = []
        queue.deliver = { request, _ in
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
        queue.ready = { true }
        var delivered: [WaitingRequest] = []
        queue.deliver = { request, _ in delivered.append(request) }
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

    private func link(_ n: Int) -> WaitingRequest { .capture(kind: "note", via: "link-\(n)") }

    /// Any app can send links, so only the newest link to an item waits. It takes no one's place.
    func testOnlyTheNewestLinkToAnItemWaits() {
        let queue = WaitingRequests(defaults: defaults, key: "waiting")
        queue.add(.openItem(ItemLink.Target(path: "a.md"), window: nil), from: .link)
        queue.add(.daily)
        queue.add(.openItem(ItemLink.Target(path: "b.md"), window: nil), from: .link)
        XCTAssertEqual(queue.items, [.daily, .openItem(ItemLink.Target(path: "b.md"), window: nil)])
        XCTAssertEqual(queue.notices, [])
    }

    /// The person's own requests, between two floods of links: all stay, in order, also after a relaunch. The links
    /// that don't fit are refused, and that is told.
    func testAFloodOfLinksNeverPushesOutWhatThePersonAsked() {
        let mine: [WaitingRequest] = [.capture(kind: "notebook", via: "intent"), .openNote("Siri.md"), .record]
        for own in mine {
            UserDefaults().removePersistentDomain(forName: suite)
            let queue = WaitingRequests(defaults: defaults, key: "waiting")
            let before = (0..<5).map(link)
            let after = (100..<(100 + WaitingRequests.maxCount - 6)).map(link)
            for request in before { XCTAssertTrue(queue.add(request, from: .link)) }
            XCTAssertTrue(queue.add(own))
            for request in after { XCTAssertTrue(queue.add(request, from: .link)) }
            XCTAssertEqual(queue.items.count, WaitingRequests.maxCount)
            for n in 1000..<1100 { XCTAssertFalse(queue.add(link(n), from: .link)) }
            XCTAssertFalse(queue.add(.openItem(ItemLink.Target(path: "a.md"), window: nil), from: .link))
            XCTAssertEqual(queue.items, before + [own] + after)
            XCTAssertEqual(queue.notices, [.full])

            let again = WaitingRequests(defaults: defaults, key: "waiting")
            XCTAssertEqual(again.notices, [.full])
            var taken: [WaitingRequest] = []
            while let next = again.take() { taken.append(next) }
            XCTAssertEqual(taken, before + [own] + after)
        }
    }

    /// A queue full of links still takes what the person asks, after what already waits.
    func testAFullQueueStillTakesWhatThePersonAsks() {
        let queue = WaitingRequests(defaults: defaults, key: "waiting")
        let links = (0..<WaitingRequests.maxCount).map(link)
        for request in links { XCTAssertTrue(queue.add(request, from: .link)) }
        let mine: [WaitingRequest] = [.capture(kind: "note", via: "intent"), .openNote("Siri.md"), .record]
        for own in mine { XCTAssertTrue(queue.add(own)) }
        XCTAssertFalse(queue.add(link(500), from: .link))
        XCTAssertEqual(queue.items, links + mine)
        XCTAssertEqual(WaitingRequests(defaults: defaults, key: "waiting").items, links + mine)
    }

    /// A full queue still lets a newer link to an item replace the one that waits: nothing else goes.
    func testAFullQueueReplacesOnlyTheOlderLinkToAnItem() {
        let queue = WaitingRequests(defaults: defaults, key: "waiting")
        queue.add(.openItem(ItemLink.Target(path: "a.md"), window: nil), from: .link)
        let links = (1..<WaitingRequests.maxCount).map(link)
        for request in links { XCTAssertTrue(queue.add(request, from: .link)) }
        let newer = WaitingRequest.openItem(ItemLink.Target(path: "b.md"), window: nil)
        XCTAssertTrue(queue.add(newer, from: .link))
        XCTAssertEqual(queue.items, links + [newer])
    }

    /// Nothing is taken off the disk until a library has loaded; a relaunch in between keeps all of it in order.
    func testRequestsStayOnDiskUntilALibraryHasLoaded() {
        let first = WaitingRequests(defaults: defaults, key: "waiting")
        first.lockedNow = { false }
        first.ready = { false }
        first.deliver = { _, _ in XCTFail("handed on without a library") }
        first.add(.openNote("Siri.md"))
        first.add(.capture(kind: "note", via: "intent"))
        first.handOn()
        turn()
        let again = WaitingRequests(defaults: defaults, key: "waiting")
        XCTAssertEqual(again.items, [.openNote("Siri.md"), .capture(kind: "note", via: "intent")])
    }

    /// What didn't happen is said after the last request, once a window can show it; until then it is kept on disk.
    func testWhatDidNotHappenIsSaidOnceAWindowCanShowIt() {
        let queue = WaitingRequests(defaults: defaults, key: "waiting")
        let start = Date(timeIntervalSince1970: 1_000_000)
        queue.add(.capture(kind: "note", via: "intent"), now: start)
        XCTAssertNil(queue.take(now: start.addingTimeInterval(3600)), "older than ten minutes")
        XCTAssertEqual(queue.notices, [.tooOld])
        queue.add(.daily)

        var locked = true, shows = false, said: [String] = [], delivered: [WaitingRequest] = []
        let again = WaitingRequests(defaults: defaults, key: "waiting")
        XCTAssertEqual(again.notices, [.tooOld])
        again.lockedNow = { locked }
        again.ready = { true }
        again.notify = { message in
            guard shows else { return false }
            said.append(message)
            return true
        }
        again.deliver = { request, _ in
            delivered.append(request)
            again.handOn()
        }
        again.handOn()
        turn()
        XCTAssertEqual(delivered, [], "behind the lock screen")
        locked = false
        again.handOn()
        turn()
        turn()
        XCTAssertEqual(delivered, [.daily])
        XCTAssertEqual(again.notices, [.tooOld], "no window showed it, but it is gone")
        shows = true
        again.handOn()
        turn()
        XCTAssertEqual(said, [WaitingRequests.Notice.tooOld.text])
        XCTAssertEqual(WaitingRequests(defaults: defaults, key: "waiting").notices, [])
    }

    private func turn() {
        let turn = expectation(description: "turn")
        DispatchQueue.main.async { turn.fulfill() }
        wait(for: [turn], timeout: 2)
    }

    /// The window a request came from is kept with it, also after a relaunch; what an older version saved has none.
    func testTheWindowIsKeptWithTheRequest() {
        WaitingRequests(defaults: defaults, key: "waiting").add(.daily, window: "w-2")
        let again = WaitingRequests(defaults: defaults, key: "waiting")
        again.lockedNow = { false }
        again.ready = { true }
        var windows: [String?] = []
        again.deliver = { _, window in windows.append(window) }
        again.handOn()
        turn()
        XCTAssertEqual(windows, ["w-2"])
        defaults.set(Data(#"[{"request":{"daily":{}},"at":1000}]"#.utf8), forKey: "waiting")
        XCTAssertEqual(WaitingRequests(defaults: defaults, key: "waiting").entries.map(\.window), [nil])
    }
}
