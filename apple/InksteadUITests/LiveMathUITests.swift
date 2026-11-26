// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Live math on the iPad page (docs/spec/tools/live-math.md). `-demo.liveMath` seeds a notebook
/// whose first page has live math on and three handwritten lines: `A = 7`, `m = A + 4 =` and
/// `n + 1 =`. Each answer is a VoiceOver button (`livemath.answer`, "Answer 11"). When the
/// simulator reads no math on the page the tests skip: reading handwriting is a device check.
final class LiveMathUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    private func openLiveMath() throws -> XCUIApplication {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        // Portrait: the page's lines are at the top and the paper below them is empty.
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always", "-demo.liveMath"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons.matching(identifier: "library.notebook")
            .matching(NSPredicate(format: "label CONTAINS %@", "Live math")).firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no Live math notebook in All notes")
        notebook.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 30), "canvas not shown")
        // The page is read when it opens.
        let any = answers(app).firstMatch
        try XCTSkipUnless(any.waitForExistence(timeout: 60), "the simulator read no math on the page")
        return app
    }

    private func answers(_ app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: "livemath.answer")
    }

    /// The answer button that shows `shown` ("11", "?").
    private func answer(_ app: XCUIApplication, _ shown: String) -> XCUIElement {
        answers(app).matching(NSPredicate(format: "label ENDSWITH %@", " " + shown)).firstMatch
    }

    private func labels(_ query: XCUIElementQuery) -> String {
        query.allElementsBoundByIndex.map(\.label).joined(separator: ", ")
    }

    /// T5: tapping an answer rings it and opens the card with Keep as ink, Copy and Hide.
    @MainActor
    func testTappingAnAnswerOpensTheCardWithItsThreeButtons() throws {
        let app = try openLiveMath()
        let eleven = answer(app, "11")
        XCTAssertTrue(eleven.waitForExistence(timeout: 10), "no 11 after m = A + 4 =: \(labels(answers(app)))")
        eleven.tap()
        let card = app.descendants(matching: .any)["livemath.card"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "no card under the answer")
        for id in ["livemath.keep", "livemath.copy", "livemath.hide"] {
            XCTAssertTrue(app.buttons[id].firstMatch.exists, "\(id) is not on the card")
        }
        // The card is a dialog VoiceOver names "Answer", and it starts with the result.
        XCTAssertEqual(card.label, "Answer", "the card isn't named Answer")
        XCTAssertTrue(card.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", "≈ 11")).firstMatch.exists,
                      "no result line ending in ≈ 11: \(labels(card.staticTexts))")
        // Hide takes the answer away, and the card with it; the toast's Undo brings it back.
        app.buttons["livemath.hide"].firstMatch.tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 5), "the card stayed")
        XCTAssertFalse(answer(app, "11").exists, "the hidden answer is still there")
        let toast = app.descendants(matching: .any)["editor.toast"].firstMatch
        XCTAssertTrue(toast.waitForExistence(timeout: 5), "no toast after Hide")
        app.buttons["editor.toast.action"].firstMatch.tap()
        XCTAssertTrue(answer(app, "11").waitForExistence(timeout: 5), "Undo didn't show the answer again")
    }

    /// Copy puts the answer on the clipboard and says so.
    @MainActor
    func testCopyingAnAnswerSaysSo() throws {
        let app = try openLiveMath()
        let eleven = answer(app, "11")
        XCTAssertTrue(eleven.waitForExistence(timeout: 10), "no 11: \(labels(answers(app)))")
        eleven.tap()
        app.buttons["livemath.copy"].firstMatch.tap()
        let copied = app.staticTexts.matching(NSPredicate(format: "label == %@", "Answer copied")).firstMatch
        XCTAssertTrue(copied.waitForExistence(timeout: 5), "no Answer copied toast")
    }

    /// T6: `n + 1 =` uses a name that isn't on the page: "?", and its card names n and says what to write.
    @MainActor
    func testAMissingNameCardNamesTheVariable() throws {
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
        XCTAssertFalse(app.buttons["livemath.keep"].firstMatch.exists, "an error card has no Keep as ink")
        // A problem card is named "Problem", says the name is missing, and closes with Done (QA-12-5).
        XCTAssertEqual(card.label, "Problem", "the error card isn't named Problem")
        XCTAssertTrue(card.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Missing \(name)")).firstMatch.exists,
                      "no Missing row: \(labels(card.staticTexts))")
        let done = app.buttons["livemath.done"].firstMatch
        XCTAssertTrue(done.exists, "no Done on the error card")
        XCTAssertGreaterThanOrEqual(missing.frame.width, 44, "the ? is narrower than 44 pt")
        done.tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 5), "Done didn't close the card")
    }

    /// T4: a new `A = 11` under `A = 7` (the lowest declaration wins) changes A: the answer of
    /// `m = A + 4 =` becomes 15 and a toast says what changed and how many answers.
    @MainActor
    func testRewritingAValueShowsTheToastWithTheCount() throws {
        let app = try openLiveMath()
        XCTAssertTrue(answer(app, "11").waitForExistence(timeout: 10), "no 11: \(labels(answers(app)))")
        let canvas = app.otherElements["editor.canvas"].firstMatch
        func line(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) {
            let from = canvas.coordinate(withNormalizedOffset: CGVector(dx: x0, dy: y0))
            from.press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: x1, dy: y1)))
        }
        // "A = 11" in straight strokes on empty paper below the three lines: an A in three strokes, which
        // the reader takes for nothing else (an x drawn here was read as X or ×, a new name).
        line(0.10, 0.56, 0.13, 0.50)
        line(0.13, 0.50, 0.16, 0.56)
        line(0.115, 0.535, 0.145, 0.535)
        line(0.20, 0.52, 0.26, 0.52)
        line(0.20, 0.545, 0.26, 0.545)
        // Each 1 as a hand writes it, a short upstroke into the top of the bar, and the two close together: two
        // bare bars apart were not read as 11 (the line got no name).
        line(0.295, 0.515, 0.31, 0.50)
        line(0.31, 0.50, 0.31, 0.56)
        line(0.325, 0.515, 0.34, 0.50)
        line(0.34, 0.50, 0.34, 0.56)
        let toast = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "A changed · 1 answer updated")).firstMatch
        XCTAssertTrue(toast.waitForExistence(timeout: 20),
                      "no toast; answers: \(labels(answers(app))); the page reads: \(canvas.value as? String ?? "")")
        XCTAssertTrue(answer(app, "15").waitForExistence(timeout: 5), "m = A + 4 = is not 15: \(labels(answers(app)))")
    }
}
