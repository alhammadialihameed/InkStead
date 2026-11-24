// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The tools on an iPhone (Phase 2 gate): the iPad's tool UI tests skip on a phone, so these walk
/// the phone's own paths. The pen button fans out the tools, More tools inserts. The pen, the
/// highlighter and the eraser draw and erase with a finger (the simulator has no pen, PEN-04
/// "always"), one eraser motion is one undo, and More tools puts a sticky note on the page and
/// opens the file picker for a video.
final class PhoneToolsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "the phone's tool paths are checked on an iPhone")
    }

    @MainActor
    private func openNotebook(fingerDrawing: String = "always") -> (XCUIApplication, XCUIElement) {
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", fingerDrawing]
        app.launchArguments += UITestLaunch.fresh()
        app.launch()
        let library = app.buttons["workspace.library"]
        if library.waitForExistence(timeout: 3) { library.tap() }
        app.tabBars.buttons["Notes"].tap()
        app.buttons["notes.allNotes"].firstMatch.tap()
        let notebook = app.buttons.matching(identifier: "library.notebook").firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 30), "canvas not shown")
        XCTAssertTrue(app.buttons["tool.fan"].waitForExistence(timeout: 10), "no pen button")
        return (app, canvas)
    }

    /// A tile of More tools, scrolled into view: the panel's sections are lazy grids, so a tile
    /// below the fold exists only once scrolled to. The panel is found by any of its tiles, since
    /// the ones at the top may go while it scrolls.
    @MainActor
    private func moreToolsTile(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        let tile = app.buttons[id].firstMatch
        let anyTile = NSPredicate(format: "identifier BEGINSWITH 'tool.' OR identifier BEGINSWITH 'insert.' OR identifier BEGINSWITH 'aid.'")
        let panel = app.scrollViews.containing(anyTile).firstMatch
        var swipes = 0
        while !(tile.exists && tile.isHittable), swipes < 6, panel.waitForExistence(timeout: 2) {
            panel.swipeUp(velocity: .slow)
            swipes += 1
        }
        return tile
    }

    /// Picks a tool from the fan the pen button opens.
    @MainActor
    private func pick(_ app: XCUIApplication, _ id: String) {
        app.buttons["tool.fan"].tap()
        let tool = app.buttons[id].firstMatch
        XCTAssertTrue(tool.waitForExistence(timeout: 5), "\(id) is not in the fan")
        tool.tap()
    }

    private func drag(_ canvas: XCUIElement, from: CGVector, to: CGVector) {
        canvas.coordinate(withNormalizedOffset: from).press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: to))
    }

    private func wait(_ condition: @escaping () -> Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter().wait(for: [expectation], timeout: 5) == .completed
    }

    /// The page's stroke count, as the canvas tells VoiceOver ("N strokes…", or "Empty page").
    private func strokes(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        if let count = Int(value.split(separator: " ").first ?? "") { return count }
        return value.isEmpty ? -1 : 0
    }

    /// Pen T3, highlighter, eraser T1 and T3 on a phone.
    @MainActor
    func testThePenTheHighlighterAndTheEraserOnAPhone() {
        let (app, canvas) = openNotebook()
        let before = strokes(canvas)
        XCTAssertGreaterThanOrEqual(before, 0, "the canvas tells no stroke count")
        drag(canvas, from: CGVector(dx: 0.2, dy: 0.62), to: CGVector(dx: 0.7, dy: 0.62))
        XCTAssertTrue(wait { self.strokes(canvas) == before + 1 }, "the pen kept no stroke: \(strokes(canvas))")

        pick(app, "tool.highlighter")
        drag(canvas, from: CGVector(dx: 0.2, dy: 0.68), to: CGVector(dx: 0.7, dy: 0.68))
        XCTAssertTrue(wait { self.strokes(canvas) == before + 2 }, "the highlighter kept no stroke: \(strokes(canvas))")

        // The precise eraser down through both cuts each in two, in one motion and one undo.
        pick(app, "tool.eraser")
        drag(canvas, from: CGVector(dx: 0.45, dy: 0.58), to: CGVector(dx: 0.45, dy: 0.72))
        XCTAssertTrue(wait { self.strokes(canvas) == before + 4 }, "the eraser did not cut both: \(strokes(canvas))")
        Thread.sleep(forTimeInterval: 0.5)
        app.buttons["editor.undo"].firstMatch.tap()
        XCTAssertTrue(wait { self.strokes(canvas) == before + 2 }, "one undo did not bring both back: \(strokes(canvas))")
    }

    /// Pen T4 and #247 on a phone: with a pen in use (finger drawing off) a one-finger drag that
    /// rests a moment first scrolls the page, with no stroke and no Straight line chip.
    @MainActor
    func testAOneFingerDragScrollsWithoutAStrokeOnAPhone() {
        let (app, canvas) = openNotebook(fingerDrawing: "never")
        let before = strokes(canvas)
        let top = canvas.frame.minY
        // The canvas element is the page in view: after a scroll past the first page it is the next
        // page, whose top is lower than the first page's was.
        let page = canvas.label
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        start.press(forDuration: 0.3, thenDragTo: end, withVelocity: 600, thenHoldForDuration: 0.1)
        XCTAssertFalse(app.staticTexts["Straight line"].exists, "a finger on its own showed the held finger's chip")
        XCTAssertTrue(wait { canvas.label != page || canvas.frame.minY < top - 50 },
                      "the page did not scroll (\(page), top \(top); now \(canvas.label), \(canvas.frame.minY))")
        // The page the drag started on, by its label: `canvas` may be the next page by now.
        let first = app.otherElements.matching(NSPredicate(format: "identifier == %@ AND label == %@", "editor.canvas", page)).firstMatch
        if first.exists {
            XCTAssertEqual(strokes(first), before, "the drag made a stroke")
        }
        XCTAssertFalse(app.buttons["editor.undo"].firstMatch.isEnabled, "the drag changed the page")
    }

    /// Sticky notes T1 and videos T1 from More tools on a phone.
    @MainActor
    func testMoreToolsInsertsAStickyNoteAndOpensTheVideoPickerOnAPhone() {
        let (app, canvas) = openNotebook(fingerDrawing: "never")
        // The sample's last page, which is nearly empty (as StickyNoteUITests on the iPad): the
        // phone has no page strip, so the page is scrolled to.
        let last = app.otherElements.matching(NSPredicate(format: "identifier == %@ AND label == %@", "editor.canvas", "Page 4 of 4")).firstMatch
        var swipes = 0
        while !last.exists, swipes < 12 {
            canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
                .press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)))
            swipes += 1
        }
        XCTAssertTrue(last.waitForExistence(timeout: 5), "page 4 not reached")
        let more = app.buttons["tool.moreTools"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "no More tools on the tray")
        more.tap()
        let sticky = app.buttons["insert.sticky"].firstMatch
        XCTAssertTrue(sticky.waitForExistence(timeout: 5), "no Sticky note in More tools")
        // The sheet is still coming up when the button exists; a tap then lands on nothing.
        XCTAssertTrue(wait { sticky.isHittable }, "Sticky note in More tools cannot be tapped")
        sticky.tap()
        let note = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Sticky note:")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5), "no sticky note on the page")

        more.tap()
        let video = moreToolsTile(app, "insert.video")
        XCTAssertTrue(video.waitForExistence(timeout: 5), "no Video in More tools")
        XCTAssertTrue(wait { video.isHittable }, "Video in More tools cannot be tapped")
        video.tap()
        // The system's document picker has a Cancel button of its own.
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), "Video opened no file picker")
        cancel.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 5))
    }
}
