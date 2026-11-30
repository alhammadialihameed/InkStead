// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// `inkstead://open` from outside the app (flow 13): what a link may ask for, its place kept through the app lock and
/// the password, one window for each link, and the question before a locked notebook (review of #992).
@MainActor
final class ItemLinkTests: XCTestCase {
    private let password = "correct horse battery"
    private let suite = "ItemLinkTests"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
        StubEncryptionState.shared.reset()
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
        StubEncryptionState.shared.reset()
        super.tearDown()
    }

    private func target(_ link: String) throws -> ItemLink.Target? {
        ItemLink.target(of: try XCTUnwrap(URL(string: link), link))
    }

    // MARK: What a link asks for

    func testACopiedLinkComesBackWhole() throws {
        let path = "A & B/50% = 1+1? #2.md"
        let url = try XCTUnwrap(ItemLink.url(path: path, pageID: "p&1", line: 7))
        XCTAssertEqual(ItemLink.target(of: url), ItemLink.Target(path: path, pageID: "p&1", line: 7))
    }

    func testOddLinks() throws {
        // The first value counts; the library refuses `..` itself, encoded or not.
        XCTAssertEqual(try target("inkstead://open?path=a.md&path=b.md&page=1&page=2&x=y"),
                       ItemLink.Target(path: "a.md", pageID: "1"))
        XCTAssertEqual(try target("inkstead://open?path=%2E%2E%2Fa.md"), ItemLink.Target(path: "../a.md"))
        XCTAssertEqual(try target("inkstead://open?path=a.md&page=&line=x"), ItemLink.Target(path: "a.md"))
        XCTAssertEqual(try target("inkstead://open?path=a.md&line=99999999999999999999"), ItemLink.Target(path: "a.md"))
        XCTAssertEqual(try target("inkstead://open?path=a.md&line=-4"), ItemLink.Target(path: "a.md", line: -4))
        for link in ["inkstead://open", "inkstead://open?path=", "inkstead://open?create=New", "inkstead://daily?path=a.md",
                     "https://open?path=a.md"] {
            XCTAssertNil(try target(link), link)
        }
    }

    func testFilesInsideANotebookAreRefused() throws {
        for path in ["X.ink/book.json", "Work/X.ink/p-1.svg", "X.INK/book.json", "/X.ink//book.json", "X.ink/a/b.md"] {
            XCTAssertTrue(ItemLink.isInsideNotebook(path), path)
        }
        for path in ["X.ink", "X.ink/", "Work/X.ink", "ink/a.md", "X.inkwell/a.md", "a.md"] {
            XCTAssertFalse(ItemLink.isInsideNotebook(path), path)
        }
        let backend = StubLibraryBackend()
        let book = try backend.createNotebook(in: "", title: "Physics")
        let store = LibraryStore(backend: backend)
        store.open(link: ItemLink.Target(path: book.path + "/book.json"))
        XCTAssertNil(store.presented)
        store.open(link: ItemLink.Target(path: book.path))
        XCTAssertNotNil(store.presented, "the notebook itself did not open")
    }

    // MARK: One window

    /// The app's link handling with its own saved values and queue.
    private func makeActions(locked: Bool = false) -> KnowledgeActions {
        let actions = KnowledgeActions(defaults: defaults)
        actions.waiting = WaitingRequests(defaults: defaults, key: "waiting")
        actions.lockedNow = { locked }
        actions.capturesWhileLocked = { false }
        return actions
    }

    private func follow(_ link: String, _ actions: KnowledgeActions, window: String) throws {
        XCTAssertTrue(actions.handle(try XCTUnwrap(URL(string: link)), window: window))
    }

    func testOnlyTheWindowTheLinkCameToTakesItAndOnlyOnce() throws {
        let actions = makeActions()
        try follow("inkstead://open?path=a.md&line=3", actions, window: "w-2")
        let item = try XCTUnwrap(actions.itemRequest)
        XCTAssertEqual(item, .openItem(ItemLink.Target(path: "a.md", line: 3), window: "w-2"))
        XCTAssertFalse(actions.takeItem(item, window: WorkspaceState.mainWindow))
        XCTAssertEqual(actions.itemRequest, item, "another window took the request off")
        XCTAssertTrue(actions.takeItem(item, window: "w-2"))
        XCTAssertNil(actions.itemRequest)
        XCTAssertFalse(actions.takeItem(item, window: "w-2"), "opened twice")
        XCTAssertFalse(defaults.bool(forKey: KnowledgeActions.unopenedKey))
    }

    /// The window closes before its library loads: one of the others takes the link, once. Another window closing
    /// changes nothing.
    func testAnotherOpenWindowTakesTheLinkOfAClosedOneOnce() throws {
        let actions = makeActions()
        try follow("inkstead://open?path=a.md&page=2", actions, window: "w-2")
        let first = try XCTUnwrap(actions.itemRequest)
        actions.windowClosed("w-4", open: ["", "w-2", "w-3"])
        XCTAssertEqual(actions.itemRequest, first)
        actions.windowClosed("w-2", open: ["", "w-3"])
        let freed = try XCTUnwrap(actions.itemRequest)
        XCTAssertEqual(freed, .openItem(ItemLink.Target(path: "a.md", pageID: "2"), window: nil))
        XCTAssertFalse(actions.takeItem(first, window: "w-2"), "the closed window still took it")
        XCTAssertTrue(actions.takeItem(freed, window: "w-3"))
        XCTAssertFalse(actions.takeItem(freed, window: ""))
        XCTAssertEqual(actions.waiting?.notices, [])
    }

    /// No window is left: the link is not opened later out of the blue, but the next launch says so.
    func testWithNoWindowLeftTheNextLaunchSaysSo() throws {
        let actions = makeActions()
        try follow("inkstead://open?path=a.md", actions, window: "w-2")
        actions.windowClosed("w-2", open: [])
        XCTAssertNil(actions.itemRequest)
        let next = makeActions()
        next.reportLeftLink()
        XCTAssertNil(next.itemRequest)
        XCTAssertEqual(next.waiting?.notices, [.linkNotOpened])
    }

    /// The system ended the app before a window took the link, without closing the window first.
    func testALinkLeftWhenTheAppQuitIsToldOnce() throws {
        try follow("inkstead://open?path=a.md", makeActions(), window: "w-2")
        let next = makeActions()
        XCTAssertEqual(next.waiting?.notices, [])
        next.reportLeftLink()
        next.reportLeftLink()
        XCTAssertEqual(next.waiting?.notices, [.linkNotOpened])
        XCTAssertFalse(defaults.bool(forKey: KnowledgeActions.unopenedKey))
    }

    // MARK: Many links

    /// Unlocked, before a library has loaded: a capture the person asked for stays first, links wait behind it, and
    /// links to items have their own place.
    func testLinksNeverReplaceAWaitingCapture() throws {
        let mine = KnowledgeActions.Request.capture(kind: "notebook", via: "intent")
        for linksFirst in [false, true] {
            UserDefaults().removePersistentDomain(forName: suite)
            let actions = makeActions()
            if !linksFirst { actions.post(mine, from: .person) }
            for n in 0..<50 {
                try follow("inkstead://capture?kind=note&via=x\(n)", actions, window: "w-2")
                try follow("inkstead://open?path=\(n).md", actions, window: "w-2")
                try follow("inkstead://tasks", actions, window: "w-2")
            }
            if linksFirst { actions.post(mine, from: .person) }
            let queue = try XCTUnwrap(actions.waiting)
            if linksFirst {
                XCTAssertEqual(actions.request, .capture(kind: "note", via: "x0"))
                XCTAssertEqual(queue.items.last, .capture(kind: "notebook", via: "intent"))
            } else {
                XCTAssertEqual(actions.request, mine)
            }
            XCTAssertEqual(actions.itemRequest, .openItem(ItemLink.Target(path: "49.md"), window: "w-2"))
            XCTAssertEqual(queue.notices, [.full])
        }
    }

    /// With the app lock on, links go to the queue as links: the person's capture keeps its place.
    func testWithTheAppLockOnLinksAreLimitedInTheQueue() throws {
        let actions = makeActions(locked: true)
        let queue = try XCTUnwrap(actions.waiting)
        queue.add(.capture(kind: "notebook", via: "intent"))
        for n in 0..<50 { try follow("inkstead://capture?kind=note&via=x\(n)", actions, window: "w-2") }
        queue.add(.openNote("Siri.md"))
        XCTAssertNil(actions.request)
        XCTAssertEqual(queue.items.first, .capture(kind: "notebook", via: "intent"))
        XCTAssertEqual(queue.items.last, .openNote("Siri.md"))
        XCTAssertEqual(queue.items.count, WaitingRequests.maxCount + 1)
        XCTAssertEqual(queue.notices, [.full])
    }

    // MARK: Waiting for a password or Face ID

    func testTheLineIsKeptThroughThePassword() throws {
        let backend = StubLibraryBackend()
        let note = try backend.createNote(in: "", title: "Diary")
        _ = try backend.setUpEncryption(password: password, recoveryCode: false)
        let path = try backend.encrypt(note.path).path
        try backend.lockEncryption()
        let store = LibraryStore(backend: backend)

        store.open(link: ItemLink.Target(path: path, line: 7))
        XCTAssertNil(store.presented, "opened without the password")
        guard case .unlock(let action) = store.encryptionPrompt else { return XCTFail("no password screen") }
        try backend.unlockEncryption(password: password)
        store.encryptionPrompt = nil
        store.continueEncryption(action)
        XCTAssertEqual(store.presented, .note(path: path, line: 7))
    }

    func testThePageIsKeptThroughThePasswordOfALockedNotebook() throws {
        let backend = StubLibraryBackend()
        let path = try lockedNotebook(backend)
        try backend.lockEncryption()
        let store = LibraryStore(backend: backend)

        store.open(link: ItemLink.Target(path: path, pageID: "p-3"))
        XCTAssertNil(store.linkedItem, "the password screen asks already")
        guard case .unlock(let action) = store.encryptionPrompt else { return XCTFail("no password screen") }
        try backend.unlockEncryption(password: password)
        store.encryptionPrompt = nil
        store.continueEncryption(action)
        XCTAssertNotNil(store.presented)
        XCTAssertEqual(store.requestedPageID, "p-3")
    }

    func testALinkToALockedNotebookAsksBeforeFaceID() throws {
        let backend = StubLibraryBackend()
        let path = try lockedNotebook(backend)
        try backend.lockNotebooks()
        XCTAssertEqual(backend.notebookAccess(path), .authenticate)
        let store = LibraryStore(backend: backend)

        store.open(link: ItemLink.Target(path: path, pageID: "p-3"))
        XCTAssertEqual(store.linkedItem?.entry.path, path)
        XCTAssertEqual(store.linkedItem?.place, OpenPlace(pageID: "p-3"))
        XCTAssertNil(store.presented)
        XCTAssertEqual(backend.notebookAccess(path), .authenticate)
    }

    private func lockedNotebook(_ backend: StubLibraryBackend) throws -> String {
        let book = try backend.createNotebook(in: "", title: "Private journal")
        _ = try backend.setUpEncryption(password: password, recoveryCode: false)
        return try backend.lockNotebook(book.path).path
    }
}
