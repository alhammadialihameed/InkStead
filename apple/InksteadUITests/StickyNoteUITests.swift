// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Sticky notes on the iPad (PAG-26, docs/spec/tools/sticky-notes.md): a finger double tap on an
/// open note types in it, instead of zooming, and the typed text is the note's (its VoiceOver
/// label reads the first line). The model side is `StickyNoteTests`.
final class StickyNoteUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testADoubleTapOnANoteTypesInIt() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "never"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 30), "canvas not shown")

        // The sample's last page, which is nearly empty.
        let last = app.buttons["strip.page.4"].firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 5), "no page 4 in the strip")
        last.tap()
        XCTAssertTrue(app.otherElements.matching(NSPredicate(format: "label == %@", "Page 4 of 4")).firstMatch.waitForExistence(timeout: 5))

        // More tools › Insert › Sticky note puts an open note in the middle of the view.
        let more = app.buttons["tool.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "no More tools")
        more.tap()
        let insert = app.buttons["insert.sticky"].firstMatch
        XCTAssertTrue(insert.waitForExistence(timeout: 5), "no Sticky note in More tools")
        XCTAssertTrue(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: insert)], timeout: 5) == .completed)
        insert.tap()
        let note = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Sticky note:")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5), "no sticky note on the page")
        XCTAssertTrue(note.label.hasSuffix("open"), "the new note is not open: \(note.label)")

        // A double tap on it opens the text editor in the note.
        note.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
        let editor = app.textViews["canvas.textEditor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "a double tap on the note did not start typing")
        editor.typeText("Bring scales\nand a ruler")

        // Typing ends with Done over the keyboard (text tool T3, as for a text box); the note keeps the text. A tap on
        // paper is no end of typing in the spec: on the iOS 26 simulator the software keyboard covers the lower page,
        // where the tap this test used to make landed on a key.
        let done = PhoneLibrary.keyboardBarButton(app, "Done")
        XCTAssertTrue(done.waitForExistence(timeout: 5), "no Done over the keyboard")
        done.tap()
        let typed = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Sticky note: Bring scales")).firstMatch
        XCTAssertTrue(typed.waitForExistence(timeout: 5),
                      "the note does not hold the typed text: \(note.exists ? note.label : "gone")")
    }
}
