// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Formulas in the iPad editor (docs/spec/tools/formula.md): lasso then Math opens the sheet with
/// the handwriting and the LaTeX (T1), Insert as formula places an object (T4), and the object goes
/// back to its handwriting (T6). The simulator may read the handwriting differently from a device,
/// so where it reads nothing the test types the formula, as the sheet asks.
final class FormulaUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    private func openNotebook() throws -> (XCUIApplication, XCUIElement) {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        // The rectangle lasso: XCUITest drags in straight lines.
        app.launchArguments += ["-pen.fingerDrawing", "always", "-canvas.lassoMode", "rectangle"]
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

    /// Writes "x + 1" low on the page with a finger, lassoes it and picks Math.
    @MainActor
    private func lassoAndMath(_ app: XCUIApplication, _ canvas: XCUIElement) {
        func line(_ from: CGVector, _ to: CGVector) {
            canvas.coordinate(withNormalizedOffset: from).press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: to))
        }
        // x
        line(CGVector(dx: 0.30, dy: 0.72), CGVector(dx: 0.34, dy: 0.77))
        line(CGVector(dx: 0.34, dy: 0.72), CGVector(dx: 0.30, dy: 0.77))
        // +
        line(CGVector(dx: 0.38, dy: 0.745), CGVector(dx: 0.42, dy: 0.745))
        line(CGVector(dx: 0.40, dy: 0.72), CGVector(dx: 0.40, dy: 0.77))
        // 1
        line(CGVector(dx: 0.46, dy: 0.72), CGVector(dx: 0.46, dy: 0.77))
        app.buttons["tool.lasso"].firstMatch.tap()
        // Corner to corner around the formula.
        line(CGVector(dx: 0.27, dy: 0.70), CGVector(dx: 0.50, dy: 0.80))
        let bar = app.otherElements["selectionBar"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "the lasso selected nothing")
        XCTAssertTrue(bar.label.contains("5"), "not the five strokes: \(bar.label)")
        app.buttons["selection.more"].firstMatch.tap()
        let math = app.buttons["selection.more.function"].firstMatch
        if !math.exists { app.otherElements["selection.moreMenu"].firstMatch.swipeUp() }
        XCTAssertTrue(math.waitForExistence(timeout: 5), "no Math in the selection's More")
        math.tap()
    }

    /// The sheet's formula field; types `fallback` when the handwriting was not read.
    @MainActor
    private func formulaField(_ app: XCUIApplication, fallback: String) -> XCUIElement {
        // A text field or a text view: waited for as either, since the sheet is still coming up
        // when this is asked (choosing one by `exists` at once picked the wrong one).
        let field = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND (elementType == %d OR elementType == %d)", "math.formula",
            XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue
        )).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "the math sheet did not open")
        // Reading takes a moment; then the field holds the best reading, or nothing.
        _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            !(field.value as? String ?? "").isEmpty
        }, object: nil)], timeout: 5)
        let value = field.value as? String ?? ""
        if value.isEmpty || value == "Type a formula or LaTeX" {
            field.tap()
            field.typeText(fallback)
        }
        return field
    }

    /// T1: the sheet shows the handwriting it reads, the formula and its LaTeX below.
    @MainActor
    func testLassoThenMathOpensTheSheetWithTheLatex() throws {
        let (app, canvas) = try openNotebook()
        lassoAndMath(app, canvas)
        XCTAssertTrue(app.images["math.handwriting"].firstMatch.waitForExistence(timeout: 10), "no handwriting preview")
        let field = formulaField(app, fallback: "x+1")
        let formula = field.value as? String ?? ""
        XCTAssertFalse(formula.isEmpty)
        // The LaTeX shows under the formula.
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS '+'")).firstMatch.waitForExistence(timeout: 5),
                      "no LaTeX under the formula")
        XCTAssertTrue(app.buttons["math.insert"].firstMatch.isEnabled)
    }

    /// T4: Insert as formula places a formula object, which is then selected (Edit formula).
    @MainActor
    func testInsertAsFormulaPlacesAnObject() throws {
        let (app, _) = try openNotebook()
        var insert = app.buttons["insert.formula"].firstMatch
        if !insert.waitForExistence(timeout: 3) {
            app.buttons["tool.more"].firstMatch.tap()
            // Formula is on a row of Insert below the fold of the lazy grid.
            insert = MoreToolsPanel.tile(app, "insert.formula")
            XCTAssertTrue(insert.waitForExistence(timeout: 5), "no Formula in More tools")
        }
        insert.tap()
        let field = formulaField(app, fallback: "2x+1=5")
        XCTAssertFalse((field.value as? String ?? "").isEmpty)
        app.buttons["math.insert"].firstMatch.tap()
        XCTAssertFalse(app.buttons["math.insert"].firstMatch.waitForExistence(timeout: 2), "the sheet stayed open")
        XCTAssertTrue(app.otherElements["selectionBar"].firstMatch.waitForExistence(timeout: 5), "no formula object was placed")
        app.buttons["selection.more"].firstMatch.tap()
        XCTAssertTrue(app.buttons["selection.editMath"].firstMatch.waitForExistence(timeout: 5), "the placed object is not a formula")
        // Typed, so it has no handwriting to go back to.
        XCTAssertFalse(app.buttons["selection.backToInk"].firstMatch.exists)
    }

    /// f12-mathsheet, f12-recognize-result, f12-recognize-error: the typed sheet has the symbol keys and a line
    /// where the formula will show; Evaluate with an unknown says to use Solve or Graph; Solve says what it solved
    /// for and offers Insert result.
    @MainActor
    func testTheTypedSheetHasSymbolsAndSolveSaysWhatItSolvedFor() throws {
        let (app, _) = try openNotebook()
        var insert = app.buttons["insert.formula"].firstMatch
        if !insert.waitForExistence(timeout: 3) {
            app.buttons["tool.more"].firstMatch.tap()
            insert = MoreToolsPanel.tile(app, "insert.formula")
            XCTAssertTrue(insert.waitForExistence(timeout: 5), "no Formula in More tools")
        }
        insert.tap()
        XCTAssertTrue(app.buttons["math.symbol.π"].firstMatch.waitForExistence(timeout: 10), "no symbol keys")
        XCTAssertTrue(app.staticTexts["The formula shows here as you type."].firstMatch.exists, "no line where the formula will show")
        let field = formulaField(app, fallback: "2x+1=5")
        XCTAssertFalse((field.value as? String ?? "").isEmpty)
        app.buttons["math.evaluate"].firstMatch.tap()
        let unknowns = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "This has unknowns")).firstMatch
        XCTAssertTrue(unknowns.waitForExistence(timeout: 5), "Evaluate with an unknown doesn't say what to use")
        app.buttons["math.solve"].firstMatch.tap()
        let solved = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Solved for")).firstMatch
        XCTAssertTrue(solved.waitForExistence(timeout: 5), "Solve doesn't say what it solved for")
        XCTAssertTrue(app.buttons["math.insertResult"].firstMatch.exists, "no Insert result")
    }

    /// T6: a formula read from handwriting goes back to it: the formula goes, the strokes stay
    /// and are selected.
    @MainActor
    func testAFormulaGoesBackToItsHandwriting() throws {
        let (app, canvas) = try openNotebook()
        let strokes = strokeCount(canvas)
        lassoAndMath(app, canvas)
        _ = formulaField(app, fallback: "x+1")
        app.buttons["math.insert"].firstMatch.tap()
        XCTAssertTrue(app.otherElements["selectionBar"].firstMatch.waitForExistence(timeout: 5), "no formula object was placed")
        app.buttons["selection.more"].firstMatch.tap()
        let back = app.buttons["selection.backToInk"].firstMatch
        if !back.exists { app.otherElements["selection.moreMenu"].firstMatch.swipeUp() }
        XCTAssertTrue(back.waitForExistence(timeout: 5), "no Back to handwriting for the formula")
        back.tap()
        let bar = app.otherElements["selectionBar"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "the handwriting is not selected")
        XCTAssertTrue(bar.label.contains("5"), "not the five strokes: \(bar.label)")
        XCTAssertEqual(strokeCount(canvas), strokes + 5, "the strokes did not stay")
    }

    private func strokeCount(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        return Int(value.split(separator: " ").first ?? "") ?? -1
    }
}
