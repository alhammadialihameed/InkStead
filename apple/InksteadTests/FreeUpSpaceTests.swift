// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Flow 5, A5-2: "Free up space" after storage stopped a recording goes back to the library, on its Trash. The
/// request is kept until the open items have closed (set while the cover was still going, it could be lost), and the
/// iPhone shows Trash on its Notes stack.
@MainActor
final class FreeUpSpaceTests: XCTestCase {
    func testWithNothingOpenTheTrashIsAskedForAtOnce() {
        let store = LibraryStore()
        var closed = false
        store.showAfterClosing(.trash) { closed = true }
        XCTAssertTrue(closed)
        XCTAssertEqual(store.sectionRequest, .trash)
        XCTAssertNil(store.sectionAfterClose)
    }

    func testWhileTheNotebookIsOpenTheTrashWaitsForTheCoverToGo() {
        let store = LibraryStore()
        store.presented = .file(URL(fileURLWithPath: "/tmp/a.pdf"))
        var closed = false
        store.showAfterClosing(.trash) { closed = true }
        XCTAssertTrue(closed)
        XCTAssertNil(store.presented, "the open items did not close")
        XCTAssertNil(store.sectionRequest, "asked for while the cover was still going")
        XCTAssertEqual(store.sectionAfterClose, .trash)

        store.openItemsClosed()
        XCTAssertEqual(store.sectionRequest, .trash)
        XCTAssertNil(store.sectionAfterClose)
    }

    func testAClosedCoverWithNothingPendingAsksForNothing() {
        let store = LibraryStore()
        store.openItemsClosed()
        XCTAssertNil(store.sectionRequest)
    }

    func testTheIPhoneShowsTrashOnItsNotesStack() {
        let trash = PhoneSectionRoute.destination(.trash)
        XCTAssertEqual(trash.tab, .notes)
        XCTAssertEqual(trash.routes, [.section(.trash)])
    }

    func testPlacesWithATabUseIt() {
        XCTAssertEqual(PhoneSectionRoute.destination(.voiceNotes).tab, .voice)
        XCTAssertEqual(PhoneSectionRoute.destination(.study).tab, .study)
        XCTAssertEqual(PhoneSectionRoute.destination(.tasks).tab, .tasks)
        XCTAssertEqual(PhoneSectionRoute.destination(.allNotes).routes, [.folder("")])
    }
}
