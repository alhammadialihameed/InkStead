// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The long-press menu of one held object, by its kind (flow 2, e2-hold-*; Ali, 2026-11-26, decision 9).
/// Ink and several things keep the whole menu, with Cut, Duplicate and Lock.
final class HoldMenuTests: XCTestCase {
    func testEachKindHasItsOwnMenu() {
        XCTAssertEqual(CanvasMenuAction.forObject(.image), [.cut, .copy, .duplicate, .crop, .altText, .addLink, .bringToFront, .delete])
        XCTAssertEqual(CanvasMenuAction.forObject(.text), [.editText, .copy, .duplicate, .delete])
        XCTAssertEqual(CanvasMenuAction.forObject(.table), [.addRow, .addColumn, .copy, .delete])
        XCTAssertEqual(CanvasMenuAction.forObject(.checkbox), [.check, .delete])
        XCTAssertEqual(CanvasMenuAction.forObject(.sticker), [.copy, .duplicate, .bringToFront, .delete])
    }

    func testOtherObjectsKeepTheWholeMenu() {
        for kind in [InkObjectKind.link, .linkCard, .frame, .connector, .unknown] {
            XCTAssertNil(CanvasMenuAction.forObject(kind), "\(kind) has its own menu")
        }
    }

    func testEveryMenuEndsWithDeleteAndNamesEachItem() {
        for kind in InkObjectKind.allCases {
            guard let menu = CanvasMenuAction.forObject(kind) else { continue }
            XCTAssertEqual(menu.last, .delete, "\(kind)'s menu doesn't end with Delete")
            for action in menu { XCTAssertFalse(action.title.isEmpty, "\(action) has no title") }
        }
    }
}
