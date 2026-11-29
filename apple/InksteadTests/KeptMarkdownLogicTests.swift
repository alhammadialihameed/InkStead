// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Flow 3 kept rows: how a note without `---` splits into slides, and Save again for a note deleted outside Inkstead.
@MainActor
final class KeptMarkdownLogicTests: XCTestCase {
    private let lab = """
        ---
        course: Physics 2
        ---
        # Lab
        Intro
        ## Method
        ```
        ---
        ```
        ## Result
        Done
        """

    func testTheTopPropertiesAndCodeAreNoBreaks() {
        XCTAssertFalse(SlideSplit.hasBreaks(lab))
        XCTAssertTrue(SlideSplit.hasBreaks("# A\n\n---\n\n# B"))
    }

    func testEachLevelMakesItsSlides() {
        XCTAssertEqual(SlideSplit.count(lab, at: .h2), 3)
        XCTAssertEqual(SlideSplit.count(lab, at: .h1), 1, "no break before the first heading")
        XCTAssertEqual(SlideSplit.count(lab, at: .whole), 1)
        let split = SlideSplit.split(lab, at: .h2)
        XCTAssertTrue(split.contains("Intro\n---\n## Method"), split)
        XCTAssertTrue(split.hasPrefix("---\ncourse: Physics 2\n---\n# Lab"), "the properties stay as they were")
        XCTAssertEqual(SlideSplit.split(lab, at: .whole), lab)
    }

    func testSaveAgainBringsADeletedNoteBack() throws {
        let library = StubLibraryBackend.shared
        let entry = try library.createNote(in: "", title: "Gone \(UUID().uuidString.prefix(6))")
        try library.openNote(entry.path).setText("# Pendulum\n\nT = 2π √(L/g)")
        let model = try MarkdownEditorModel(library: library, path: entry.path)
        XCTAssertFalse(model.fileIsGone)
        _ = try library.trash(entry.path)
        XCTAssertTrue(model.fileIsGone, "the deleted file is not seen as gone")
        model.saveAgain()
        XCTAssertFalse(model.fileIsGone, "Save again did not bring it back")
        XCTAssertEqual(try library.openNote(model.path).text(), "# Pendulum\n\nT = 2π √(L/g)")
    }
}
