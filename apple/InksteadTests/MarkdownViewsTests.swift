// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// AUD-23 in a Markdown note: the views' Copy to notes toast goes at the next edit, so its Undo (the note's own) only
/// ever takes back the copy.
@MainActor
final class MarkdownViewsTests: XCTestCase {
    func testTheNextEditFiresOnceThenClears() throws {
        let library = StubLibraryBackend.shared
        let entry = try library.createNote(in: "", title: "Views \(UUID().uuidString.prefix(6))")
        try library.openNote(entry.path).setText("# Pendulum\n\nThe period depends on length.")
        let model = try MarkdownEditorModel(library: library, path: entry.path)
        var fired = 0
        model.onNextEdit = { fired += 1 }
        let end = (model.text as NSString).length
        model.userEdited(range: NSRange(location: end, length: 0), replacement: "!", newText: model.text + "!")
        XCTAssertEqual(fired, 1)
        XCTAssertNil(model.onNextEdit, "the hook stays after the edit")
        model.userEdited(range: NSRange(location: end + 1, length: 0), replacement: "?", newText: model.text + "?")
        XCTAssertEqual(fired, 1, "it fired twice")
    }
}
