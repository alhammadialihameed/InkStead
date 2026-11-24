// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The library stays under the open notebooks (the workspace is a full-screen cover over it, so
/// Back is instant and zooms back to the tile). VoiceOver and the keyboard must not reach it there:
/// while a notebook is open, the library's controls are not in the accessibility tree; after Back
/// they are again (#261).
final class LibraryUnderEditorUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testTheLibraryUnderAnOpenNotebookIsOutOfReach() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad library and its tiles")
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "never"]
        app.launchArguments += UITestLaunch.fresh()
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        let sort = app.buttons["library.sort"].firstMatch
        XCTAssertTrue(sort.exists, "the library's Sort button is missing before opening")
        notebook.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 30), "canvas not shown")

        // Under the editor: neither Sort nor the notebook tiles are reachable.
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            !sort.exists && !app.buttons["library.notebook"].firstMatch.exists
        }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 5), .completed,
                       "the library under the open notebook is still in the accessibility tree")

        // Back: the library is reachable again.
        app.buttons["editor.back"].firstMatch.tap()
        XCTAssertTrue(sort.waitForExistence(timeout: 10), "the library's Sort button did not come back after Back")
    }
}
