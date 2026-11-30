// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// With several iPad windows, each request runs once, in the window it came from. The windows all see the same list;
/// `take(for:)` is what each of them runs from.
@MainActor
final class RequestsRunOnceTests: XCTestCase {
    private let suite = "RequestsRunOnceTests"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func makeActions() -> KnowledgeActions {
        let actions = KnowledgeActions(defaults: defaults)
        actions.waiting = WaitingRequests(defaults: defaults, key: "waiting")
        actions.lockedNow = { false }
        actions.capturesWhileLocked = { false }
        return actions
    }

    /// Everything on the New menu runs in its own window, whichever window looks first, and once.
    func testTheNewMenuRunsOnceInItsOwnWindow() {
        let requests: [KnowledgeActions.Request] = [
            .newChecklist(parent: "Work"), .newFromTemplate(parent: "Work"), .newBase(parent: "Work"),
            .newFromDefaultTemplate(parent: "Work", template: "Templates/Plan.md"),
        ]
        for request in requests {
            let actions = makeActions()
            actions.open(request, in: "w-2")
            XCTAssertNil(actions.take(for: WorkspaceState.mainWindow), "ran in another window")
            XCTAssertEqual(actions.take(for: "w-2"), request)
            XCTAssertNil(actions.take(for: "w-2"), "ran twice")
            XCTAssertNil(actions.take(for: WorkspaceState.mainWindow), "ran twice")
        }
    }

    /// New in two windows at the same time: each runs its own, and neither replaces the other.
    func testNewInTwoWindowsKeepsBoth() {
        let actions = makeActions()
        actions.open(.newChecklist(parent: "A"), in: "w-2")
        actions.open(.newBase(parent: "B"), in: WorkspaceState.mainWindow)
        XCTAssertEqual(actions.take(for: WorkspaceState.mainWindow), .newBase(parent: "B"))
        XCTAssertEqual(actions.take(for: "w-2"), .newChecklist(parent: "A"))
        XCTAssertEqual(actions.posted, [])
    }

    /// One capture link with two windows open makes one note, in the window the link came to.
    func testOneCaptureWithTwoWindowsRunsOnce() throws {
        let actions = makeActions()
        let link = try XCTUnwrap(URL(string: "inkstead://capture?kind=note&via=widget"))
        XCTAssertTrue(actions.handle(link, window: "w-2"))
        var ran: [String] = []
        for window in [WorkspaceState.mainWindow, "w-2", WorkspaceState.mainWindow, "w-2"] {
            while let request = actions.take(for: window) {
                XCTAssertEqual(request, .capture(kind: "note", via: "widget"))
                ran.append(window)
            }
        }
        XCTAssertEqual(ran, ["w-2"])
        XCTAssertEqual(actions.waiting?.items, [])
    }

    /// A capture from Siri before any library has loaded has no window: the first one to load takes it, once.
    func testACaptureWithoutAWindowRunsOnce() {
        let actions = makeActions()
        actions.post(.capture(kind: "notebook", via: "intent"), from: .person)
        XCTAssertEqual(actions.take(for: "w-3"), .capture(kind: "notebook", via: "intent"))
        XCTAssertNil(actions.take(for: "w-2"))
    }

    /// A second capture waits behind the first, with its window.
    func testASecondCaptureWaitsWithItsWindow() {
        let actions = makeActions()
        actions.post(.capture(kind: "note", via: "a"), from: .person, window: "w-2")
        actions.post(.capture(kind: "note", via: "b"), from: .person, window: "w-3")
        XCTAssertEqual(actions.posted.count, 1)
        XCTAssertEqual(actions.waiting?.entries.map(\.window), ["w-3"])
        XCTAssertEqual(actions.waiting?.items, [.capture(kind: "note", via: "b")])
    }

    /// The window closes before its library loads: another takes the capture once; what was chosen on screen in the
    /// closed window goes with it, and other windows keep theirs.
    func testAClosedWindowsCaptureGoesToAnotherOnce() {
        let actions = makeActions()
        actions.open(.capture(kind: "note", via: "widget"), in: "w-2")
        actions.open(.newChecklist(parent: ""), in: "w-2")
        actions.open(.newBase(parent: ""), in: "w-3")
        actions.windowClosed("w-2", open: ["w-3", "w-4"])
        XCTAssertEqual(actions.take(for: "w-4"), .capture(kind: "note", via: "widget"))
        XCTAssertNil(actions.take(for: "w-4"))
        XCTAssertEqual(actions.take(for: "w-3"), .newBase(parent: ""))
        XCTAssertNil(actions.take(for: "w-3"))
        XCTAssertEqual(actions.posted, [])
    }

    /// With no window left, a capture and today's note wait on disk for the next one, in order, even when many links
    /// wait already.
    func testWithNoWindowLeftACaptureWaitsOnDisk() throws {
        let actions = makeActions()
        let queue = try XCTUnwrap(actions.waiting)
        let links = (0..<WaitingRequests.maxCount).map { WaitingRequest.capture(kind: "note", via: "link-\($0)") }
        for link in links { XCTAssertTrue(queue.add(link, from: .link)) }
        actions.open(.capture(kind: "notebook", via: "intent"), in: "w-2")
        actions.open(.daily, in: nil)
        actions.windowClosed("w-2", open: [])
        XCTAssertEqual(actions.posted, [])
        XCTAssertEqual(WaitingRequests(defaults: defaults, key: "waiting").items,
                       links + [.capture(kind: "notebook", via: "intent"), .daily])
    }
}
