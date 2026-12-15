// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// A locked tab in the open items (train 5, `locked`): it showed an empty page with Unlock instead of the password
/// screen, because the shell's password sheet can't show under the open items' cover.
@MainActor
final class LockedTabTests: XCTestCase {
    private let notebook = PresentedItem.notebook(NotebookItem(id: "Optics.ink", title: "Optics", kind: "notebook", modified: .now))

    func testOnlyTheScreenOnTopAsksForThePassword() {
        XCTAssertTrue(EncryptionPromptHost.presents(isCovering: false, coveringScreens: 0), "the shell, nothing over it")
        XCTAssertFalse(EncryptionPromptHost.presents(isCovering: true, coveringScreens: 0))
        XCTAssertTrue(EncryptionPromptHost.presents(isCovering: true, coveringScreens: 1), "the open items over the shell")
        XCTAssertFalse(EncryptionPromptHost.presents(isCovering: false, coveringScreens: 1), "the shell under a cover")
    }

    func testALockedTabStaysClosedUntilItsAccessIsOpen() {
        XCTAssertTrue(WorkspaceLock.isClosed(notebook, path: "Optics.ink") { _ in .unlock })
        XCTAssertTrue(WorkspaceLock.isClosed(notebook, path: "Optics.ink") { _ in .authenticate })
        XCTAssertFalse(WorkspaceLock.isClosed(notebook, path: "Optics.ink") { _ in .open })
        let secret = PresentedItem.note(path: "Secret.md.age", line: nil)
        XCTAssertTrue(WorkspaceLock.isClosed(secret, path: "Secret.md.age") { _ in .unlock })
        XCTAssertFalse(WorkspaceLock.isClosed(secret, path: "Secret.md.age") { _ in .open })
        // Not known yet (no library): closed, never one frame of the page.
        XCTAssertTrue(WorkspaceLock.isClosed(notebook, path: "Optics.ink") { _ in nil })
        XCTAssertTrue(WorkspaceLock.isClosed(secret, path: "Secret.md.age") { _ in nil })
        // A plain note and a PDF are never closed here; the PDF reader asks for a PDF's own password.
        XCTAssertFalse(WorkspaceLock.isClosed(.note(path: "Plain.md", line: nil), path: "Plain.md") { _ in nil })
        XCTAssertFalse(WorkspaceLock.isClosed(.document(path: "Paper.pdf"), path: "Paper.pdf") { _ in nil })
    }

    func testOnlyLockedNotebooksHideTheirTitle() {
        let hidden = EL.tr("Locked notebook")
        XCTAssertEqual(LibraryStore.tabTitle("Optics", lockedNotebook: true, titleHidden: true), hidden)
        XCTAssertEqual(LibraryStore.tabTitle("Optics", lockedNotebook: true, titleHidden: false), "Optics")
        XCTAssertEqual(LibraryStore.tabTitle("Optics", lockedNotebook: true, titleHidden: nil), hidden, "unreadable: hidden")
        // Encrypted notes and password PDFs keep the file name.
        XCTAssertEqual(LibraryStore.tabTitle("Secret", lockedNotebook: false, titleHidden: nil), "Secret")
        XCTAssertEqual(LibraryStore.tabTitle("Paper.pdf", lockedNotebook: false, titleHidden: true), "Paper.pdf")
    }
}
