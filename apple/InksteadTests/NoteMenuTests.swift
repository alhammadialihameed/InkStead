// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// The note's menus (docs/spec/tools/note-menu.md T5): Delete page is dimmed on the only page.
final class NoteMenuTests: XCTestCase {
    func testDeletePageIsDimmedOnlyOnTheOnlyPage() {
        XCTAssertFalse(PageMenuRules.canDelete(pages: 1))
        XCTAssertTrue(PageMenuRules.canDelete(pages: 2))
        XCTAssertTrue(PageMenuRules.canDelete(pages: 40))
    }

    func testAMoreRowIsOnUnlessDimmed() {
        let row = MoreRow(id: "editor.deletePage", title: Text("Delete page"), symbol: "trash", destructive: true, kind: .action {})
        XCTAssertTrue(row.enabled)
        let dimmed = MoreRow(id: "editor.deletePage", title: Text("Delete page"), symbol: "trash", destructive: true, enabled: false, kind: .action {})
        XCTAssertFalse(dimmed.enabled)
    }
}
