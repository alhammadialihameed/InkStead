// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The library is out of VoiceOver's reach only while the open items cover it (#554).
final class LibraryCoverTests: XCTestCase {
    func testCoveredFromTheCoverAppearingUntilTheItemsClose() {
        var cover = LibraryCover()
        cover.coverAppeared(stillShown: true)
        XCTAssertTrue(cover.isCovered)
        cover.shownChanged(false)
        XCTAssertFalse(cover.isCovered)
    }

    /// Opened and closed quickly: the cover's content can appear after the items were closed. The
    /// library is on screen then, and must stay reachable.
    func testACoverAppearingAfterTheItemsClosedCoversNothing() {
        var cover = LibraryCover()
        cover.shownChanged(false)
        cover.coverAppeared(stillShown: false)
        XCTAssertFalse(cover.isCovered)
    }
}
