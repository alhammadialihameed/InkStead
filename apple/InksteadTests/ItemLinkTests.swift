// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// `inkstead://open` from outside the app (flow 13): what a link may ask for, its place kept through the app lock and
/// the password, one window for each link, and the question before a locked notebook (review of #992).
@MainActor
final class ItemLinkTests: XCTestCase {
    private let password = "correct horse battery"

    override func setUp() {
        super.setUp()
        StubEncryptionState.shared.reset()
    }

    override func tearDown() {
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

    func testOnlyTheWindowTheLinkCameToTakesItAndOnlyOnce() throws {
        let actions = KnowledgeActions()
        XCTAssertTrue(actions.handle(try XCTUnwrap(URL(string: "inkstead://open?path=a.md&line=3")), window: "w-2"))
        let request = try XCTUnwrap(actions.request)
        XCTAssertEqual(request, .openItem(ItemLink.Target(path: "a.md", line: 3), window: "w-2"))
        XCTAssertFalse(actions.takeItem(request, window: WorkspaceState.mainWindow))
        XCTAssertEqual(actions.request, request, "another window took the request off")
        XCTAssertTrue(actions.takeItem(request, window: "w-2"))
        XCTAssertNil(actions.request)
        XCTAssertFalse(actions.takeItem(request, window: "w-2"), "opened twice")
    }

    func testALinkWithoutAWindowIsTakenOnce() {
        let actions = KnowledgeActions()
        let request = KnowledgeActions.Request.openItem(ItemLink.Target(path: "a.md"), window: nil)
        actions.request = request
        XCTAssertTrue(actions.takeItem(request, window: "w-2"))
        XCTAssertFalse(actions.takeItem(request, window: WorkspaceState.mainWindow))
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
