// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 12's kept rows (owner-kept-rows.md) on the iPad: Math settings › Answer color, and Correct the reading from a
/// live math answer card. `-demo.liveMath` seeds a notebook whose first page reads `A = 7`, `m = A + 4 =` and `n + 1 =`;
/// where the simulator reads no math on the page the live math test skips, as LiveMathUITests does.
final class LiveMathKeptRowsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    private func launch(_ arguments: [String]) throws -> XCUIApplication {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always"] + arguments + UITestLaunch.fresh(language: "en")
        UITestLaunch.silenceLogs(app)
        app.launch()
        return app
    }

    /// Opens the typed formula sheet from Insert › Formula (or More tools).
    @MainActor
    private func openFormulaSheet(_ app: XCUIApplication) {
        var insert = app.buttons["insert.formula"].firstMatch
        if !insert.waitForExistence(timeout: 3) {
            app.buttons["tool.more"].firstMatch.tap()
            insert = MoreToolsPanel.tile(app, "insert.formula")
            XCTAssertTrue(insert.waitForExistence(timeout: 5), "no Formula in More tools")
        }
        insert.tap()
        XCTAssertTrue(app.buttons["math.insert"].firstMatch.waitForExistence(timeout: 10), "the formula sheet did not open")
    }

    /// The sheet's Answer color control, scrolled into view.
    @MainActor
    private func answerColor(_ app: XCUIApplication) -> XCUIElement {
        let control = app.descendants(matching: .any)["math.answerColor"].firstMatch
        var tries = 0
        while !(control.exists && control.isHittable) && tries < 6 {
            app.swipeUp()
            tries += 1
        }
        XCTAssertTrue(control.exists, "no Answer color in the sheet's settings")
        return control
    }

    /// Math settings › Answer color: Pen color is picked, and the sheet shows it again when it opens next time.
    @MainActor
    func testAnswerColorPenColorIsKept() throws {
        let app = try launch([])
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 30), "canvas not shown")
        openFormulaSheet(app)
        let control = answerColor(app)
        let blue = control.buttons["Ink blue"].firstMatch
        let pen = control.buttons["Pen color"].firstMatch
        XCTAssertTrue(blue.isSelected, "Ink blue is not the first choice")
        pen.tap()
        XCTAssertTrue(pen.isSelected, "Pen color did not take")
        app.navigationBars.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.buttons["math.insert"].firstMatch.waitForNonExistence(timeout: 5), "the sheet stayed open")
        openFormulaSheet(app)
        XCTAssertTrue(answerColor(app).buttons["Pen color"].firstMatch.isSelected, "Pen color was not kept")
    }

    /// Correct the reading: the 11 of `m = A + 4 =` offers Correct A; A typed as 9 makes the answer 13, and the
    /// toast's Undo puts 7 back (11).
    @MainActor
    func testCorrectingAValueRecalculatesTheAnswer() throws {
        let app = try launch(["-demo.liveMath"])
        let notebook = app.buttons.matching(identifier: "library.notebook")
            .matching(NSPredicate(format: "label CONTAINS %@", "Live math")).firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no Live math notebook in All notes")
        notebook.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 30), "canvas not shown")
        let answers = app.descendants(matching: .any).matching(identifier: "livemath.answer")
        func answer(_ shown: String) -> XCUIElement {
            answers.matching(NSPredicate(format: "label ENDSWITH %@", " " + shown)).firstMatch
        }
        try XCTSkipUnless(answers.firstMatch.waitForExistence(timeout: 60), "the simulator read no math on the page")
        try XCTSkipUnless(answer("11").waitForExistence(timeout: 10), "m = A + 4 = was not read as 11")
        answer("11").tap()
        let correct = app.buttons["livemath.correct.A"].firstMatch
        XCTAssertTrue(correct.waitForExistence(timeout: 5), "no Correct A on the card of 11")
        correct.tap()
        XCTAssertTrue(app.descendants(matching: .any)["livemath.correctCard"].firstMatch.waitForExistence(timeout: 5),
                      "Correct the reading did not open")
        let field = app.textFields["livemath.correct.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no Value of A field")
        XCTAssertEqual(field.value as? String, "7", "the field does not start from the reading")
        let save = app.buttons["livemath.correct.save"].firstMatch
        XCTAssertFalse(save.isEnabled, "Save is on before the value changed")
        field.tap()
        field.typeText(XCUIKeyboardKey.delete.rawValue + "9")
        XCTAssertTrue(save.isEnabled, "Save stays off with a new value")
        save.tap()
        XCTAssertTrue(answer("13").waitForExistence(timeout: 20), "m = A + 4 = did not become 13")
        let undo = app.buttons["editor.toast.action"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "no What changed toast with Undo")
        undo.tap()
        XCTAssertTrue(answer("11").waitForExistence(timeout: 20), "Undo did not put the reading 7 back")
    }
}
