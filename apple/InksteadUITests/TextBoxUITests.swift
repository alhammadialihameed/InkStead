// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Text boxes in the editor (docs/spec/tools/text.md): a drag with the text tool makes a box as
/// wide as the drag (T1); on an iPhone, Done is hittable while the format bar shows (T3); at the
/// largest text size the format bar still has Done in view (T8). The pen tap (T2) needs an Apple
/// Pencil; `TextBoxToolTests` checks it on the canvas itself.
final class TextBoxUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// The sample notebook in portrait, with `arguments` added to the usual launch.
    @MainActor
    private func openNotebook(_ arguments: [String] = []) -> (XCUIApplication, XCUIElement) {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += arguments
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        if !PhoneLibrary.usesTabletShell(app) {
            // Tabs from an earlier run come back over the library.
            let library = app.buttons["workspace.library"]
            if library.waitForExistence(timeout: 3) { library.tap() }
            // At the largest text sizes on a short screen (the Duo's cover) All notes is below the fold.
            PhoneLibrary.showNotes(app)
            let all = app.buttons["notes.allNotes"].firstMatch
            XCTAssertTrue(all.waitForExistence(timeout: 10), "no All notes")
            all.tap()
        }
        let notebook = app.buttons.matching(identifier: "library.notebook").firstMatch
        // At the largest text sizes the tile is below the fold of a lazy grid, so not made yet.
        for _ in 0..<4 where !notebook.waitForExistence(timeout: 5) { app.swipeUp() }
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 30), "canvas not shown")
        return (app, canvas)
    }

    /// Opens the welcome page's text box with a finger tap; returns its editor.
    @MainActor
    private func editWelcomeBox(_ app: XCUIApplication) -> XCUIElement {
        let box = app.staticTexts["Text box: Swipe left for the next page"].firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 5), "the welcome page changed")
        box.tap()
        let editor = app.textViews["canvas.textEditor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "a tap on the text box did not edit it")
        return editor
    }

    /// Done in the bar over the keyboard: on screen, inside the window and hittable.
    @MainActor
    private func assertDoneInView(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let done = PhoneLibrary.keyboardBarButton(app, "Done")
        XCTAssertTrue(done.waitForExistence(timeout: 5), "no Done over the keyboard", file: file, line: line)
        XCTAssertTrue(done.isHittable, "Done is not hittable", file: file, line: line)
        let window = app.windows.firstMatch.frame
        XCTAssertTrue(window.contains(done.frame), "Done runs off the screen: \(done.frame) in \(window)", file: file, line: line)
        // The format buttons are there too.
        XCTAssertTrue(PhoneLibrary.keyboardBarButton(app, "Bold").exists, "no format bar", file: file, line: line)
        done.tap()
        XCTAssertTrue(wait { !app.textViews["canvas.textEditor"].firstMatch.exists }, "Done did not close the editor", file: file, line: line)
    }

    /// T1: with the text tool, a drag across empty paper makes a box as wide as the drag, from
    /// where it started, open for typing.
    @MainActor
    func testADragWithTheTextToolMakesAFixedWidthBox() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        // A finger draws, so the drag is the text tool's, as the Pencil's would be.
        let (app, canvas) = openNotebook(["-pen.fingerDrawing", "always"])
        let text = app.buttons["tool.text"].firstMatch
        if !text.waitForExistence(timeout: 3) {
            app.buttons["tool.more"].firstMatch.tap()
            XCTAssertTrue(text.waitForExistence(timeout: 5), "no Text in More tools")
        }
        text.tap()
        // In the upper half: the keyboard covers the lower half, and the page does not yet scroll
        // a box out from under it (on the list for after the Pencil test).
        let start = EditorPage.point(canvas, 0.2, 0.38)
        let end = EditorPage.point(canvas, 0.6, 0.40)
        start.press(forDuration: 0.05, thenDragTo: end)
        let editor = app.textViews["canvas.textEditor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "the drag did not make a text box")
        let width = end.screenPoint.x - start.screenPoint.x
        XCTAssertEqual(editor.frame.width, width, accuracy: width * 0.1, "the box is not as wide as the drag")
        XCTAssertEqual(editor.frame.minX, start.screenPoint.x, accuracy: 24)
        // The text wraps inside that width.
        editor.typeText("A line long enough to wrap in a box this wide, and then some more words")
        XCTAssertEqual(editor.frame.width, width, accuracy: width * 0.1, "the box grew wider")
        XCTAssertGreaterThan(editor.frame.height, 40, "the text did not wrap")
    }

    /// A box made low on the page scrolls above the keyboard while it is typed in, and stays
    /// there as it grows (HIG: keep the field being edited in view).
    @MainActor
    func testABoxLowOnThePageStaysAboveTheKeyboard() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        let (app, canvas) = openNotebook(["-pen.fingerDrawing", "always"])
        let text = app.buttons["tool.text"].firstMatch
        if !text.waitForExistence(timeout: 3) {
            app.buttons["tool.more"].firstMatch.tap()
            XCTAssertTrue(text.waitForExistence(timeout: 5), "no Text in More tools")
        }
        text.tap()
        let start = EditorPage.point(canvas, 0.2, 0.74)
        start.press(forDuration: 0.05, thenDragTo: EditorPage.point(canvas, 0.6, 0.76))
        let editor = app.textViews["canvas.textEditor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "the drag did not make a text box")
        let keyboard = app.keyboards.firstMatch
        guard keyboard.waitForExistence(timeout: 5) else { throw XCTSkip("no on-screen keyboard (a hardware keyboard is connected)") }
        for words in ["A line long enough to wrap in this box,", " and another one after it,", " and a third to make it grow"] {
            editor.typeText(words)
            XCTAssertTrue(wait { editor.frame.maxY <= keyboard.frame.minY + 1 },
                          "the box is under the keyboard: \(editor.frame), keyboard \(keyboard.frame)")
        }
    }

    /// T3: on an iPhone the bar over the keyboard shows the format buttons with Done in view.
    @MainActor
    func testOnAnIPhoneDoneIsHittableWithTheFormatBar() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the iPhone editor")
        let (app, _) = openNotebook(["-pen.fingerDrawing", "never"])
        // The iPhone keyboard's bar: the open Duo has the iPad layout and keyboard (FoldUITests checks its editor).
        try XCTSkipIf(PhoneLibrary.isWideWindow(app), "the open Duo has the iPad layout")
        _ = editWelcomeBox(app)
        assertDoneInView(app)
    }

    /// T8: at the largest accessibility text size, Done is still in view and hittable.
    @MainActor
    func testAtTheLargestTextSizeDoneStaysInView() throws {
        let (app, _) = openNotebook(["-pen.fingerDrawing", "never",
                                     "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        _ = editWelcomeBox(app)
        assertDoneInView(app)
    }

    private func wait(_ condition: @escaping () -> Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter().wait(for: [expectation], timeout: 5) == .completed
    }
}
