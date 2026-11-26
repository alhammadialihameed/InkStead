// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Touch input (#179, ADR 0001): with finger drawing off, one finger on its
/// own scrolls the page. It makes no stroke and never shows the held finger's
/// chip ("Straight line"). A one-finger double tap switches between page width
/// and the previous zoom. The held finger and taps while the pen writes need a
/// real Apple Pencil; their rules are covered by the core's tests.
final class TouchInputUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testAOneFingerDragScrollsWithoutAStrokeOrTheChip() throws {
        let (app, canvas) = try openNotebook()

        let strokesBefore = strokes(canvas)
        let top = canvas.frame.minY
        // The finger rests a moment, as a hand does, and then drags up; not so
        // far that the next page becomes the one being edited (#198).
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        start.press(forDuration: 0.3, thenDragTo: end, withVelocity: 600, thenHoldForDuration: 0.1)

        XCTAssertFalse(app.staticTexts["Straight line"].exists, "a finger on its own showed the held finger's chip")
        let scrolled = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in canvas.frame.minY < top - 50 }, object: nil
        )
        XCTAssertEqual(XCTWaiter().wait(for: [scrolled], timeout: 5), .completed,
                       "the page did not scroll (top \(top), now \(canvas.frame.minY))")
        XCTAssertEqual(strokes(canvas), strokesBefore, "the drag made a stroke")
        XCTAssertFalse(app.buttons["editor.undo"].firstMatch.isEnabled, "the drag changed the page")
    }

    @MainActor
    func testADoubleTapSwitchesBetweenPageWidthAndThePreviousZoom() throws {
        let (app, canvas) = try openNotebook()
        let pageWidth = canvas.frame.width
        // Bring the empty lower half of the first page to the middle, where
        // no text box takes the tap (#193).
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.75))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.45)),
                   withVelocity: 300, thenHoldForDuration: 0.3)
        // Zoom in with a pinch, then double tap: page width, and back.
        window.pinch(withScale: 3, velocity: 1)
        XCTAssertTrue(wait { canvas.frame.width > pageWidth * 1.1 }, "the pinch did not zoom in: \(canvas.frame.width)")
        let zoomed = canvas.frame.width
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
        XCTAssertTrue(wait { abs(canvas.frame.width - pageWidth) < 2 }, "not back to page width: \(canvas.frame.width)")
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
        XCTAssertTrue(wait { abs(canvas.frame.width - zoomed) < zoomed * 0.03 },
                      "not back to the previous zoom: \(canvas.frame.width), was \(zoomed)")
        XCTAssertFalse(app.buttons["editor.undo"].firstMatch.isEnabled, "the double tap changed the page")
    }

    /// A finger tap on a text box edits it while the pen tool is on (#193);
    /// table cells go the same way (#173).
    @MainActor
    func testAFingerTapOnATextBoxEditsIt() throws {
        let (app, _) = try openNotebook()
        XCTAssertTrue(app.buttons["tool.ballpoint"].firstMatch.isSelected, "the pen tool is not on")
        let box = app.staticTexts["Text box: Swipe left for the next page"].firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 5), "the welcome page changed")
        box.tap()
        let editor = app.textViews["canvas.textEditor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "a finger tap on the text box did not edit it")
        XCTAssertTrue((editor.value as? String ?? "").contains("Swipe left for the next page"), "\(editor.value ?? "")")
    }

    @MainActor
    func testPinchZoomStopsAtFourHundredPercentOfPageWidth() throws {
        let (app, canvas) = try openNotebook()
        let pageWidth = canvas.frame.width
        let window = app.windows.firstMatch
        // Far in: 400 % of page width at most (the core's limit).
        window.pinch(withScale: 8, velocity: 2)
        XCTAssertTrue(wait { canvas.frame.width > pageWidth * 1.5 }, "the pinch did not zoom in")
        window.pinch(withScale: 8, velocity: 2)
        XCTAssertTrue(wait { abs(canvas.frame.width / pageWidth - 4) < 0.05 },
                      "not 400 %: \(canvas.frame.width / pageWidth)")
        // 50 %: XCUITest's own pinch in does not zoom this page out, so the
        // lower limit is checked by the unit tests and by hand (argent).
    }

    /// A long press on an empty spot opens a menu there; Text box puts a
    /// text box at that spot (#194). The press makes no stroke and no scroll.
    @MainActor
    func testALongPressOnAnEmptySpotInsertsThere() throws {
        let (app, canvas) = try openNotebook()
        let top = canvas.frame.minY
        let strokesBefore = strokes(canvas)
        // Low on the page, under the welcome text: empty paper.
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.62)).press(forDuration: 0.8)
        let textBox = app.menuItems["Text box"].firstMatch
        XCTAssertTrue(textBox.waitForExistence(timeout: 5), "no menu after a long press")
        XCTAssertTrue(app.menuItems["Table"].firstMatch.exists)
        XCTAssertTrue(app.menuItems["Image"].firstMatch.exists)
        XCTAssertEqual(strokes(canvas), strokesBefore, "the long press made a stroke")
        XCTAssertEqual(canvas.frame.minY, top, accuracy: 1, "the long press scrolled")
        textBox.tap()
        let editor = app.textViews["canvas.textEditor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "Text box did not start a text box")
        // At the spot: the editor's top left is where the finger rested.
        let spot = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.62)).screenPoint
        XCTAssertEqual(editor.frame.minX, spot.x, accuracy: 24)
        XCTAssertEqual(editor.frame.minY, spot.y, accuracy: 24)
    }

    /// A table works with a finger alone (#173): a tap on a cell edits it,
    /// and the bar over the keyboard adds rows and columns one after another
    /// without tapping the cell again.
    @MainActor
    func testATableIsEditedWithAFingerAlone() throws {
        let (app, canvas) = try openNotebook()
        let spot = CGVector(dx: 0.3, dy: 0.62)
        canvas.coordinate(withNormalizedOffset: spot).press(forDuration: 0.8)
        let table = app.menuItems["Table"].firstMatch
        XCTAssertTrue(table.waitForExistence(timeout: 5), "no menu after a long press")
        table.tap()
        // The table's top left is at the spot; its cells are 96 by 28 pt.
        let scale = canvas.frame.width / 595.28
        canvas.coordinate(withNormalizedOffset: spot).withOffset(CGVector(dx: 144 * scale, dy: 42 * scale)).tap()
        let editor = app.textViews["canvas.textEditor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "a finger tap on a cell did not edit it")
        editor.typeText("Hi")
        let rowBelow = app.buttons["Row below"].firstMatch
        XCTAssertTrue(rowBelow.waitForExistence(timeout: 5), "no table bar while editing a cell")
        rowBelow.tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "adding a row closed the cell")
        let columnAfter = app.buttons["Column after"].firstMatch
        XCTAssertTrue(columnAfter.waitForExistence(timeout: 5), "the table bar went away after adding a row")
        columnAfter.tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "adding a column closed the cell")
        let deleteRow = app.buttons["Delete row"].firstMatch
        XCTAssertTrue(deleteRow.waitForExistence(timeout: 5), "the table bar went away after adding a column")
        deleteRow.tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "deleting a row closed the cell")
    }

    /// Turning Draw with finger on says how to scroll now, and its Turn off turns it off again (e2-finger).
    @MainActor
    func testTurningFingerDrawingOnSaysHowToScroll() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        let toggle = app.buttons["editor.fingerDrawing"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 30), "no Draw with finger in the bar")
        if toggle.isSelected { toggle.tap() }
        XCTAssertTrue(wait { !toggle.isSelected }, "the switch did not turn off")
        toggle.tap()
        let said = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Finger drawing on")).firstMatch
        XCTAssertTrue(said.waitForExistence(timeout: 5), "no toast after turning finger drawing on")
        let off = app.buttons["editor.toast.action"].firstMatch
        XCTAssertEqual(off.label, "Turn off")
        off.tap()
        XCTAssertTrue(wait { !toggle.isSelected }, "Turn off didn't turn finger drawing off")
    }

    /// The Draw with finger switch in the bar applies at once: a one-finger
    /// drag draws instead of scrolling, and off again it scrolls (#195).
    @MainActor
    func testTheDrawWithFingerSwitchAppliesAtOnce() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        XCUIDevice.shared.orientation = .portrait
        // No -pen.fingerDrawing here: a launch argument would outrank the switch.
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 30), "canvas not shown")
        let toggle = app.buttons["editor.fingerDrawing"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "no Draw with finger in the bar")
        // Whatever it starts as, turn it on.
        if !toggle.isSelected { toggle.tap() }
        XCTAssertTrue(wait { toggle.isSelected }, "the switch did not turn on")
        let before = strokes(canvas)
        let top = canvas.frame.minY
        let drag = { (canvas: XCUIElement) in
            canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.65))
                .press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)))
        }
        drag(canvas)
        XCTAssertTrue(wait { self.strokes(canvas) == before + 1 }, "a finger did not draw: \(strokes(canvas))")
        XCTAssertEqual(canvas.frame.minY, top, accuracy: 1, "the drag scrolled")
        // Off: the same drag scrolls and draws nothing.
        toggle.tap()
        XCTAssertTrue(wait { !toggle.isSelected }, "the switch did not turn off")
        drag(canvas)
        XCTAssertTrue(wait { canvas.frame.minY < top - 20 }, "the drag did not scroll")
        XCTAssertEqual(strokes(canvas), before + 1, "the drag drew")
    }

    /// A one-finger scroll that pauses never becomes a shape (#196): no
    /// stroke and no shape, however long it rests.
    @MainActor
    func testAScrollThatPausesNeverBecomesAShape() throws {
        let (app, canvas) = try openNotebook()
        let before = strokes(canvas)
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: 400, thenHoldForDuration: 1.5)
        XCTAssertEqual(strokes(canvas), before, "the scroll made a stroke or a shape")
        XCTAssertFalse(app.buttons["editor.undo"].firstMatch.isEnabled, "the scroll changed the page")
    }

    /// Page flow (PAG-09, #198): the pages are below each other; scrolling
    /// down goes on to the next page, which becomes the page being edited.
    @MainActor
    func testScrollingDownGoesOnToTheNextPage() throws {
        let (app, canvas) = try openNotebook()
        let number = app.staticTexts["editor.pageNumber"].firstMatch
        XCTAssertTrue(number.label.hasPrefix("Page 1"), number.label)
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
        // A slow drag that comes to rest, then a flick that glides on.
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: 800, thenHoldForDuration: 0.2)
        start.press(forDuration: 0.05, thenDragTo: end)
        XCTAssertTrue(wait { !number.label.hasPrefix("Page 1") }, "the view did not go on to a next page: \(number.label)")
        XCTAssertFalse(app.buttons["editor.undo"].firstMatch.isEnabled, "scrolling changed a page")
    }

    /// Page flow (PAG-09, #199): horizontal in Notebook settings, then a
    /// sideways swipe with one finger turns the page, both ways.
    @MainActor
    func testSidewaysSwipesTurnThePageInTheHorizontalFlow() throws {
        let (app, canvas) = try openNotebook()
        try chooseInNotebookSettings(app, ["notebookSettings.pageFlow.horizontal"])
        let number = app.staticTexts["editor.pageNumber"].firstMatch
        XCTAssertTrue(number.label.hasPrefix("Page 1"), number.label)
        let right = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
        let left = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        // One finger to the left: the next page; to the right: back.
        right.press(forDuration: 0.05, thenDragTo: left)
        XCTAssertTrue(wait { number.label.hasPrefix("Page 2") }, "the swipe did not turn the page: \(number.label)")
        left.press(forDuration: 0.05, thenDragTo: right)
        XCTAssertTrue(wait { number.label.hasPrefix("Page 1") }, "the swipe did not turn back: \(number.label)")
        XCTAssertFalse(app.buttons["editor.undo"].firstMatch.isEnabled, "swiping changed a page")
    }

    /// In a right-to-left notebook the next page is on the left: a swipe to
    /// the right turns to it (PAG-09).
    @MainActor
    func testInARightToLeftNotebookTheNextPageIsOnTheLeft() throws {
        let (app, canvas) = try openNotebook()
        try chooseInNotebookSettings(app, ["notebookSettings.direction.rtl", "notebookSettings.pageFlow.horizontal"])
        let number = app.staticTexts["editor.pageNumber"].firstMatch
        XCTAssertTrue(number.label.hasPrefix("Page 1"), number.label)
        let right = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
        let left = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        right.press(forDuration: 0.05, thenDragTo: left)
        XCTAssertTrue(wait { number.label.hasPrefix("Page 1") }, "nothing comes before page 1: \(number.label)")
        left.press(forDuration: 0.05, thenDragTo: right)
        XCTAssertTrue(wait { number.label.hasPrefix("Page 2") }, "the swipe did not turn the page: \(number.label)")
    }

    /// Opens Notebook settings from More, taps the choices, and closes it.
    @MainActor
    private func chooseInNotebookSettings(_ app: XCUIApplication, _ choices: [String]) throws {
        app.buttons["editor.more"].firstMatch.tap()
        let settings = app.buttons["editor.more.settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "no Notebook settings")
        settings.tap()
        for id in choices {
            let choice = app.buttons[id].firstMatch
            XCTAssertTrue(choice.waitForExistence(timeout: 5), "no \(id)")
            choice.tap()
        }
        let close = app.buttons["notebookSettings.close"].firstMatch
        close.tap()
        XCTAssertTrue(wait { !close.exists }, "Notebook settings stayed open")
    }

    /// The sample notebook, with finger drawing off. Portrait: the page fills
    /// the width and is taller than the view.
    @MainActor
    private func openNotebook() throws -> (XCUIApplication, XCUIElement) {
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
        return (app, canvas)
    }

    private func wait(_ condition: @escaping () -> Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter().wait(for: [expectation], timeout: 5) == .completed
    }

    private func strokes(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        return Int(value.split(separator: " ").first ?? "") ?? -1
    }
}
