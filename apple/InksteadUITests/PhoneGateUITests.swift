// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The Phase 2 gate's rules on an iPhone that only iPad UI tests checked (docs/spec/tools/gate.md, the rows marked
/// "iPad only" in the iPhone column). The same behaviour through the phone's own paths: tools from the pen button's
/// fan, the rest from More tools, the page fitted to the width. A finger draws (PEN-04 "always"), as the simulator has
/// no pen, unless a test says otherwise. Pen T4 and the pen, highlighter and eraser are in PhoneToolsUITests; the
/// lasso's bar in PhoneUITests.testTheSelectionBarFitsThePhone; the page menu in NoteMenuUITests.
final class PhoneGateUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "the phone's paths are checked on an iPhone")
    }

    /// A failed test keeps a picture of the screen: these run on the iPhones and on the Duo's cover, whose pages differ.
    override func tearDown() {
        if let run = testRun, !run.hasSucceeded {
            MainActor.assumeIsolated {
                let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                shot.name = "failed-\(name)"
                shot.lifetime = .keepAlways
                add(shot)
            }
        }
        super.tearDown()
    }

    // MARK: Helpers

    /// The sample notebook (or the one whose title contains `titled`), with the given launch arguments.
    @MainActor
    private func open(_ arguments: [String] = ["-pen.fingerDrawing", "always"], titled: String? = nil) -> (XCUIApplication, XCUIElement) {
        let app = XCUIApplication()
        app.launchArguments += arguments
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let canvas = PhoneLibrary.openNotebook(app, titled: titled)
        XCTAssertTrue(app.buttons["tool.fan"].waitForExistence(timeout: 10), "no pen button")
        return (app, canvas)
    }

    /// A tool from the fan the pen button opens (the pens, the eraser, the lasso).
    @MainActor
    private func pick(_ app: XCUIApplication, _ id: String) {
        let fan = app.buttons["tool.fan"].firstMatch
        // The pen button names the tool in hand: the pick is checked by it, and tried once more. On the Duo's cover a
        // tap on the lasso's place left the highlighter in hand (batch 2); if that happens again the fan's frames
        // and a picture are kept, to tell the app's hit areas from the test.
        for attempt in 0..<2 {
            fan.tap()
            let tool = app.buttons[id].firstMatch
            XCTAssertTrue(tool.waitForExistence(timeout: 5), "\(id) is not in the fan")
            let name = tool.label
            let frames = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tool.'")).allElementsBoundByIndex
                .filter { $0.exists && $0.frame.height > 0 }
                .map { "\($0.identifier) \($0.frame.integral)" }
            tool.tap()
            _ = tool.waitForNonExistence(timeout: 2)
            if fan.label.hasPrefix(name) { return }
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = "fan-pick-\(id)-\(attempt)"
            shot.lifetime = .keepAlways
            add(shot)
            let note = XCTAttachment(string: "asked \(id) (\(name)), in hand \(fan.label); fan: \(frames.joined(separator: ", "))")
            note.name = "fan-frames-\(id)-\(attempt)"
            note.lifetime = .keepAlways
            add(note)
        }
        XCTFail("\(id) is not in hand after two picks: \(fan.label)")
    }

    /// A tool or an insert from More tools on the tray (laser, text, tape, table…).
    @MainActor
    private func moreTools(_ app: XCUIApplication, _ id: String) {
        let more = app.buttons["tool.moreTools"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "no More tools on the tray")
        more.tap()
        let tile = app.buttons[id].firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5), "\(id) is not in More tools")
        tile.tap()
    }

    @MainActor
    private func drag(_ canvas: XCUIElement, from: CGVector, to: CGVector) {
        EditorPage.point(canvas, from.dx, from.dy).press(forDuration: 0.05, thenDragTo: EditorPage.point(canvas, to.dx, to.dy))
    }

    private func wait(_ timeout: TimeInterval = 5, _ condition: @escaping () -> Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// The page's stroke count, as the canvas tells VoiceOver ("N strokes…", or "Empty page").
    private func strokes(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        if let count = Int(value.split(separator: " ").first ?? "") { return count }
        return value.isEmpty ? -1 : 0
    }

    // MARK: Ruler T1

    /// Ruler T1 on a phone (the owner's beta, #168): with the ruler out, a finger stroke drawn just above its edge
    /// is kept as one ruled line and its length shows.
    @MainActor
    func testAStrokeAlongTheRulerIsARuledLineOnAPhone() {
        let (app, canvas) = open()
        // The iPhone's page: the open Duo has the iPad editor, checked by RulerUITests.
        if PhoneLibrary.isWideWindow(app) { return }
        let more = app.buttons["tool.moreTools"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "no More tools on the tray")
        more.tap()
        let tile = MoreToolsPanel.tile(app, "aid.ruler")
        XCTAssertTrue(tile.waitForExistence(timeout: 5), "no Ruler in More tools")
        tile.tap()
        let ruler = app.descendants(matching: .any)["editor.ruler"].firstMatch
        XCTAssertTrue(ruler.waitForExistence(timeout: 5), "the ruler did not show")
        let before = strokes(canvas)
        let edge = ruler.frame, page = canvas.frame
        let from = max(edge.minX, page.minX) + 40, to = min(edge.maxX, page.maxX) - 40
        let origin = app.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: from, dy: edge.minY - 6))
            .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: to, dy: edge.minY - 4)))
        XCTAssertTrue(wait { self.strokes(canvas) == before + 1 }, "no stroke kept: \(strokes(canvas))")
        let length = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' cm' OR label ENDSWITH ' in'")).firstMatch
        XCTAssertTrue(length.waitForExistence(timeout: 5), "the ruled line's length did not show")
    }

    // MARK: Pen T9

    /// Pen T9: a two-finger tap undoes one stroke, and Redo has it.
    @MainActor
    func testATwoFingerTapUndoesOneStrokeOnAPhone() {
        let (app, canvas) = open()
        let before = strokes(canvas)
        for y in [0.62, 0.68] {
            drag(canvas, from: CGVector(dx: 0.25, dy: y), to: CGVector(dx: 0.65, dy: y + 0.01))
        }
        XCTAssertTrue(wait { self.strokes(canvas) == before + 2 }, "two strokes were not kept: \(strokes(canvas))")
        // Past the guard after a stroke, then two fingers tap once.
        Thread.sleep(forTimeInterval: 0.5)
        canvas.twoFingerTap()
        XCTAssertTrue(wait { self.strokes(canvas) == before + 1 }, "the tap did not undo one stroke: \(strokes(canvas))")
        XCTAssertTrue(app.buttons["editor.redo"].firstMatch.isEnabled, "nothing to redo after the tap")
    }

    // MARK: Lasso T6, text box T1: a long press on empty paper

    /// Lasso T6 and text box T1: a long press on empty paper opens the insert menu there (Text box, Table, Image),
    /// draws nothing and doesn't scroll; Text box starts a box at the spot.
    @MainActor
    func testALongPressOnEmptyPaperInsertsThereOnAPhone() {
        let (app, canvas) = open(["-pen.fingerDrawing", "never"])
        let top = canvas.frame.minY
        let before = strokes(canvas)
        let spot = CGVector(dx: 0.3, dy: 0.62)
        EditorPage.point(canvas, spot.dx, spot.dy).press(forDuration: 0.8)
        let textBox = app.menuItems["Text box"].firstMatch
        XCTAssertTrue(textBox.waitForExistence(timeout: 5), "no menu after a long press")
        XCTAssertTrue(app.menuItems["Table"].firstMatch.exists, "no Table in the menu")
        XCTAssertEqual(strokes(canvas), before, "the long press made a stroke")
        XCTAssertEqual(canvas.frame.minY, top, accuracy: 1, "the long press scrolled")
        textBox.tap()
        let editor = app.textViews["canvas.textEditor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "Text box did not start a text box")
        let point = EditorPage.point(canvas, spot.dx, spot.dy).screenPoint
        XCTAssertEqual(editor.frame.minX, point.x, accuracy: 24)
    }

    /// Text box T1: a drag with the text tool (from More tools) makes a box as wide as the drag, and the text wraps.
    @MainActor
    func testADragWithTheTextToolMakesAFixedWidthBoxOnAPhone() {
        let (app, canvas) = open()
        moreTools(app, "tool.text")
        // In the upper half: the keyboard covers the lower half.
        let start = EditorPage.point(canvas, 0.15, 0.30)
        let end = EditorPage.point(canvas, 0.75, 0.32)
        start.press(forDuration: 0.05, thenDragTo: end)
        let editor = app.textViews["canvas.textEditor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "the drag did not make a text box")
        let width = end.screenPoint.x - start.screenPoint.x
        XCTAssertEqual(editor.frame.width, width, accuracy: width * 0.15, "the box is not as wide as the drag")
        editor.typeText("A line")
        let oneLine = editor.frame.height
        // The box's height has padding, so a wrap is measured against one line of this box, not a fixed size (the
        // first iPhone run's box had wrapped to two lines at 26.5 pt, under the 40 pt the test asked for).
        editor.typeText(" long enough to wrap in a box this wide on a phone, even at the small scale of a phone's page")
        XCTAssertEqual(editor.frame.width, width, accuracy: width * 0.15, "the box grew wider")
        // A second line adds one line height, not the box's padding: on the iPhone one line was 17.8 pt and two
        // 26.5 pt (1.49 times), so more than 1.25 times one line is a wrap and one line stays at 1.0.
        XCTAssertGreaterThan(editor.frame.height, oneLine * 1.25, "the text did not wrap (one line is \(oneLine) pt)")
    }

    // MARK: Shapes T3, T8

    /// Shapes T3: with a pen in use, a one-finger scroll that pauses at its end makes no shape and no stroke.
    @MainActor
    func testAScrollThatPausesNeverBecomesAShapeOnAPhone() {
        let (app, canvas) = open(["-pen.fingerDrawing", "never"])
        let page = canvas.label
        let before = strokes(canvas)
        let start = EditorPage.point(canvas, 0.5, 0.7)
        let end = EditorPage.point(canvas, 0.5, 0.5)
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: 400, thenHoldForDuration: 1.5)
        XCTAssertFalse(app.buttons["editor.undo"].firstMatch.isEnabled, "the scroll changed the page")
        // On a phone the scroll brings the next page into focus, and "editor.canvas" then describes that page
        // (the first iPhone run read page 2's 4 strokes against page 1's 7). Count on the page it started on.
        if canvas.label != page {
            end.press(forDuration: 0.05, thenDragTo: start)
            XCTAssertTrue(wait { canvas.label == page }, "did not get back to \(page): \(canvas.label)")
        }
        XCTAssertEqual(strokes(canvas), before, "the scroll made a stroke or a shape")
    }

    /// Shapes T8: the lasso's More › Convert to shapes turns a rough line into a clean shape.
    @MainActor
    func testConvertToShapesInTheLassoMenuOnAPhone() {
        let (app, canvas) = open()
        // The ballpoint: the tool in hand can be another one from an earlier test on this device (run 4 on the cover
        // drew with the highlighter, and its stroke wasn't what the lasso tap picked). Only when it isn't in hand:
        // tapping the tool in hand again opens its pen box over the page (run 5: "the stroke was not kept").
        // The pen button names the tool in hand ("Highlighter"); isSelected on the fan's item read true for the
        // ballpoint while the highlighter was in hand (run 5c on the cover), so the label decides.
        let fan = app.buttons["tool.fan"].firstMatch
        if !fan.label.hasPrefix("Ballpoint") {
            fan.tap()
            let ballpoint = app.buttons["tool.ballpoint"].firstMatch
            XCTAssertTrue(ballpoint.waitForExistence(timeout: 5), "tool.ballpoint is not in the fan")
            ballpoint.tap()
            XCTAssertTrue(ballpoint.waitForNonExistence(timeout: 3), "the fan stayed open")
        }
        XCTAssertTrue(fan.label.hasPrefix("Ballpoint"), "the ballpoint is not in hand: \(fan.label)")
        let before = strokes(canvas)
        drag(canvas, from: CGVector(dx: 0.25, dy: 0.66), to: CGVector(dx: 0.65, dy: 0.67))
        XCTAssertTrue(wait { self.strokes(canvas) == before + 1 }, "the stroke was not kept")
        pick(app, "tool.lasso")
        EditorPage.point(canvas, 0.45, 0.665).tap()
        let more = app.buttons["selection.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "no selection bar after the lasso tap")
        more.tap()
        let convert = app.buttons["selection.more.square.on.circle"].firstMatch
        if !convert.waitForExistence(timeout: 3) { app.otherElements["selection.moreMenu"].firstMatch.swipeUp() }
        XCTAssertTrue(convert.waitForExistence(timeout: 5), "no Convert to shapes in More")
        convert.tap()
        XCTAssertTrue(app.staticTexts["Converted to clean shapes"].firstMatch.waitForExistence(timeout: 5), "the stroke was not converted")
        XCTAssertEqual(strokes(canvas), before + 1, "the shape did not replace the stroke")
    }

    // MARK: Laser T1, tape T2

    /// Laser T1: the laser (from More tools) leaves nothing on the page and nothing to undo.
    @MainActor
    func testALaserLoopLeavesNothingOnThePageOnAPhone() {
        let (app, canvas) = open()
        let undo = app.buttons["editor.undo"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "no Undo")
        XCTAssertFalse(undo.isEnabled, "something to undo before the laser")
        let before = strokes(canvas)
        moreTools(app, "tool.laser")
        drag(canvas, from: CGVector(dx: 0.4, dy: 0.6), to: CGVector(dx: 0.6, dy: 0.6))
        drag(canvas, from: CGVector(dx: 0.6, dy: 0.6), to: CGVector(dx: 0.5, dy: 0.72))
        drag(canvas, from: CGVector(dx: 0.5, dy: 0.72), to: CGVector(dx: 0.4, dy: 0.6))
        sleep(2)  // past the trail's fade (1.5 s by default)
        XCTAssertEqual(strokes(canvas), before, "the laser left a stroke")
        XCTAssertFalse(undo.isEnabled, "the laser made something to undo")
    }

    /// Tape T2: a tap reveals a strip of tape and a second tap covers it again.
    @MainActor
    func testATapRevealsTapeAndASecondTapCoversItOnAPhone() {
        let (app, canvas) = open(["-pen.fingerDrawing", "always", "-canvas.tapeFreehand", "NO"])
        moreTools(app, "tool.tape")
        drag(canvas, from: CGVector(dx: 0.25, dy: 0.66), to: CGVector(dx: 0.65, dy: 0.66))
        let strip = app.buttons["page.tape"].firstMatch
        XCTAssertTrue(strip.waitForExistence(timeout: 5), "the strip was not kept")
        XCTAssertEqual(strip.value as? String, "Covered")
        EditorPage.point(canvas, 0.45, 0.66).tap()
        XCTAssertTrue(wait { strip.value as? String == "Revealed" }, "a tap did not reveal the strip: \(strip.value ?? "")")
        // Past the double tap window, so this is a second single tap.
        sleep(1)
        EditorPage.point(canvas, 0.45, 0.66).tap()
        XCTAssertTrue(wait { strip.value as? String == "Covered" }, "a second tap did not cover it: \(strip.value ?? "")")
    }

    // MARK: Table T3

    /// Table T3: with a pen in use, a one-finger drag that starts on a table scrolls the page, opens no cell and
    /// draws nothing.
    @MainActor
    func testADragThatStartsOnATableScrollsAndOpensNoCellOnAPhone() {
        let (app, canvas) = open(["-pen.fingerDrawing", "never"])
        // Empty paper below the sample's list on a phone (0.55 is its last handwritten line, which a long press
        // selects, as it should), as in testALongPressOnEmptyPaperInsertsThereOnAPhone.
        let spot = CGVector(dx: 0.2, dy: 0.62)
        EditorPage.point(canvas, spot.dx, spot.dy).press(forDuration: 0.8)
        let table = app.menuItems["Table"].firstMatch
        XCTAssertTrue(table.waitForExistence(timeout: 5), "no menu after a long press")
        table.tap()
        // Leave the new table's selection with a tap on the paper beside it.
        EditorPage.point(canvas, 0.92, 0.45).tap()
        XCTAssertTrue(wait { !app.otherElements["selectionBar"].firstMatch.exists }, "a tap on the paper did not end the table's selection")
        sleep(1)
        // Follow this page by its label: after a scroll, "first match" can be the next page.
        let page = app.otherElements.matching(identifier: "editor.canvas").matching(NSPredicate(format: "label == %@", canvas.label)).firstMatch
        let before = strokes(page)
        let top = page.frame.minY
        // Inside the table's first cells (96 × 28 pt at the page's scale).
        let scale = canvas.frame.width / 595.28
        let start = EditorPage.point(canvas, spot.dx, spot.dy).withOffset(CGVector(dx: 60 * scale, dy: 42 * scale))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -220)), withVelocity: 600, thenHoldForDuration: 0.1)
        XCTAssertTrue(wait { !page.exists || page.frame.minY < top - 50 }, "the page did not scroll (top \(top), now \(page.frame.minY))")
        XCTAssertFalse(app.textViews["canvas.textEditor"].firstMatch.exists, "the drag opened a cell")
        if page.exists { XCTAssertEqual(strokes(page), before, "the drag drew") }
    }

    // MARK: Formula T1

    /// Formula T1: handwriting selected with the lasso, then More › Math, opens the math sheet with the formula
    /// read from it (or, when the simulator reads nothing, a field to type it).
    @MainActor
    func testLassoThenMathOpensTheSheetOnAPhone() {
        // The rectangle lasso: XCUITest drags in straight lines.
        let (app, canvas) = open(["-pen.fingerDrawing", "always", "-canvas.lassoMode", "rectangle"])
        // The iPhone's page: on the open Duo the same strokes would cross the hinge and the tray in the left half;
        // its editor is checked by FoldUITests.
        if PhoneLibrary.isWideWindow(app) { return }
        // x + 1, in straight strokes on empty paper.
        drag(canvas, from: CGVector(dx: 0.30, dy: 0.62), to: CGVector(dx: 0.36, dy: 0.67))
        drag(canvas, from: CGVector(dx: 0.36, dy: 0.62), to: CGVector(dx: 0.30, dy: 0.67))
        drag(canvas, from: CGVector(dx: 0.40, dy: 0.645), to: CGVector(dx: 0.46, dy: 0.645))
        drag(canvas, from: CGVector(dx: 0.43, dy: 0.62), to: CGVector(dx: 0.43, dy: 0.67))
        drag(canvas, from: CGVector(dx: 0.50, dy: 0.62), to: CGVector(dx: 0.50, dy: 0.67))
        pick(app, "tool.lasso")
        drag(canvas, from: CGVector(dx: 0.26, dy: 0.60), to: CGVector(dx: 0.55, dy: 0.70))
        let bar = app.otherElements["selectionBar"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "the lasso selected nothing")
        XCTAssertTrue(bar.label.contains("5"), "not the five strokes: \(bar.label)")
        app.buttons["selection.more"].firstMatch.tap()
        let math = app.buttons["selection.more.function"].firstMatch
        if !math.waitForExistence(timeout: 3) { app.otherElements["selection.moreMenu"].firstMatch.swipeUp() }
        XCTAssertTrue(math.waitForExistence(timeout: 5), "no Math in the selection's More")
        math.tap()
        // Whatever kind of field it is: the choice between a text field and a text view was made right after the
        // tap, while the sheet was still coming up, and then waited 10 s for the wrong kind (batch 3: the sheet was
        // open with a "math.formula" TextField).
        let field = app.descendants(matching: .any).matching(identifier: "math.formula")
            .matching(NSPredicate(format: "elementType IN %@", [XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue]))
            .firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "the math sheet did not open")
        _ = wait { !(field.value as? String ?? "").isEmpty }
        let value = field.value as? String ?? ""
        if value.isEmpty || value == "Type a formula or LaTeX" {
            field.tap()
            field.typeText("x+1")
        }
        XCTAssertTrue(app.buttons["math.insert"].firstMatch.waitForExistence(timeout: 5), "no Insert in the math sheet")
        XCTAssertTrue(app.buttons["math.insert"].firstMatch.isEnabled)
    }

    // MARK: Live math T4, T6

    private func answers(_ app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: "livemath.answer")
    }

    private func answer(_ app: XCUIApplication, _ shown: String) -> XCUIElement {
        answers(app).matching(NSPredicate(format: "label ENDSWITH %@", " " + shown)).firstMatch
    }

    private func labels(_ query: XCUIElementQuery) -> String {
        query.allElementsBoundByIndex.map(\.label).joined(separator: ", ")
    }

    /// The Live math notebook, read when it opens; skipped when the simulator reads no math.
    @MainActor
    private func openLiveMath() throws -> XCUIApplication {
        let (app, _) = open(["-pen.fingerDrawing", "always", "-demo.liveMath"], titled: "Live math")
        try XCTSkipUnless(answers(app).firstMatch.waitForExistence(timeout: 60), "the simulator read no math on the page")
        return app
    }

    /// Live math T4: rewriting a value recomputes what depends on it and says so in a toast.
    @MainActor
    func testRewritingAValueShowsTheToastWithTheCountOnAPhone() throws {
        let app = try openLiveMath()
        XCTAssertTrue(answer(app, "11").waitForExistence(timeout: 10), "no 11: \(labels(answers(app)))")
        let canvas = app.otherElements["editor.canvas"].firstMatch
        // "A = 11" in straight strokes on empty paper below the three lines: an A in three strokes, which
        // the reader takes for nothing else (an x drawn here was read as X or ×, a new name).
        drag(canvas, from: CGVector(dx: 0.10, dy: 0.56), to: CGVector(dx: 0.13, dy: 0.50))
        drag(canvas, from: CGVector(dx: 0.13, dy: 0.50), to: CGVector(dx: 0.16, dy: 0.56))
        drag(canvas, from: CGVector(dx: 0.115, dy: 0.535), to: CGVector(dx: 0.145, dy: 0.535))
        drag(canvas, from: CGVector(dx: 0.20, dy: 0.52), to: CGVector(dx: 0.26, dy: 0.52))
        drag(canvas, from: CGVector(dx: 0.20, dy: 0.545), to: CGVector(dx: 0.26, dy: 0.545))
        // Each 1 as a hand writes it, a short upstroke into the top of the bar, and the two close together: two
        // bare bars apart were not read as 11 (the line got no name).
        drag(canvas, from: CGVector(dx: 0.295, dy: 0.515), to: CGVector(dx: 0.31, dy: 0.50))
        drag(canvas, from: CGVector(dx: 0.31, dy: 0.50), to: CGVector(dx: 0.31, dy: 0.56))
        drag(canvas, from: CGVector(dx: 0.325, dy: 0.515), to: CGVector(dx: 0.34, dy: 0.50))
        drag(canvas, from: CGVector(dx: 0.34, dy: 0.50), to: CGVector(dx: 0.34, dy: 0.56))
        let toast = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "A changed · 1 answer updated")).firstMatch
        XCTAssertTrue(toast.waitForExistence(timeout: 20),
                      "no toast; answers: \(labels(answers(app))); the page reads: \(canvas.value as? String ?? "")")
        XCTAssertTrue(answer(app, "15").waitForExistence(timeout: 5), "m = A + 4 = is not 15: \(labels(answers(app)))")
    }

    /// Live math T6: a ? for a name that has no value opens a card that names the variable and says what to write.
    @MainActor
    func testAMissingNameCardNamesTheVariableOnAPhone() throws {
        let app = try openLiveMath()
        let missing = answer(app, "?")
        XCTAssertTrue(missing.waitForExistence(timeout: 10), "no ? after n + 1 =: \(labels(answers(app)))")
        missing.tap()
        let card = app.descendants(matching: .any)["livemath.card"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "no card under the ?")
        // The name as the page reads it (the demo writes n): the card names it and says what to write.
        let title = card.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "^[A-Za-z] isn.*")).firstMatch
        XCTAssertTrue(title.exists, "the card doesn't name the variable: \(labels(card.staticTexts))")
        let name = String(title.label.prefix(1))
        XCTAssertTrue(card.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Write \(name) =")).firstMatch.exists,
                      "the card doesn't say what to write")
    }
}
