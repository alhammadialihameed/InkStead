// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 6's owner-kept rows on the page, on iPad: a tap on a card mark says which deck and when the card is due, and
/// its Review now opens a session of that card (`card-mark`); a long press on a tape strip opens its menu with Peel or
/// Cover, the same for the whole page, and Color and pattern… (`tape-menu`, `tape-peeled-menu`).
final class KeptCanvasFlow6UITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += arguments
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        return app
    }

    @MainActor
    func testACardMarkOpensItsPopoverAndReviewNowItsSession() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = launch(["-pen.fingerDrawing", "always"])
        EditorPage.openNewNotebook(app)
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "canvas not shown")

        // A word of "handwriting", then a card from it with Lasso picks cards and a typed answer.
        EditorPage.point(app, canvas, 0.3, 0.2).press(forDuration: 0.1, thenDragTo: EditorPage.point(app, canvas, 0.55, 0.22))
        sleep(1)
        let lassoCards = app.buttons["editor.lassoCards"].firstMatch
        XCTAssertTrue(lassoCards.waitForExistence(timeout: 5), "Lasso picks cards not in the title bar")
        lassoCards.tap()
        EditorPage.point(app, canvas, 0.42, 0.21).tap()
        var answer = app.textFields["card.answerText"].firstMatch
        if !answer.waitForExistence(timeout: 5) { answer = app.textViews["card.answerText"].firstMatch }
        XCTAssertTrue(answer.waitForExistence(timeout: 5), "the lasso did not open the card panel")
        answer.tap()
        answer.typeText("The pendulum")
        app.buttons["card.save"].firstMatch.tap()
        sleep(2)
        // The pen again, so a tap is a tap and not a lasso.
        app.buttons["tool.ballpoint"].firstMatch.tap()

        let mark = app.buttons["page.cardMark"].firstMatch
        XCTAssertTrue(mark.waitForExistence(timeout: 10), "no card mark on the page after the card was saved")
        mark.tap()
        let popover = app.descendants(matching: .any)["cardMark.popover"].firstMatch
        XCTAssertTrue(popover.waitForExistence(timeout: 5), "a tap on the card mark opened nothing")
        XCTAssertTrue(app.staticTexts["cardMark.title"].firstMatch.label.hasPrefix("Flashcard in "),
                      "the popover does not say the deck: \(app.staticTexts["cardMark.title"].firstMatch.label)")
        let due = app.staticTexts["cardMark.due"].firstMatch
        XCTAssertTrue(due.waitForExistence(timeout: 5), "the popover does not say when the card is due")
        XCTAssertEqual(due.label, "New, not studied yet.")

        let review = app.buttons["cardMark.reviewNow"].firstMatch
        XCTAssertTrue(review.exists, "no Review now")
        review.tap()
        XCTAssertTrue(app.buttons["study.flip"].firstMatch.waitForExistence(timeout: 10), "Review now opened no session of the card")
        app.buttons["study.flip"].firstMatch.tap()
        let easy = app.buttons["study.rate.4"].firstMatch
        XCTAssertTrue(easy.waitForExistence(timeout: 5), "no rating after the flip")
        easy.tap()
        // One card: the summary follows.
        XCTAssertTrue(app.buttons["study.done"].firstMatch.waitForExistence(timeout: 10), "the session was not of the one card")
    }

    /// The welcome notebook with one straight strip low on the page, where there is only paper (as TapeUITests).
    @MainActor
    private func openWithTape() throws -> (XCUIApplication, XCUIElement, XCUIElement) {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        XCUIDevice.shared.orientation = .portrait
        let app = launch(["-pen.fingerDrawing", "always", "-canvas.tapeFreehand", "NO"])
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 30), "canvas not shown")
        app.buttons["tool.more"].firstMatch.tap()
        let tool = app.buttons["tool.tape"].firstMatch
        XCTAssertTrue(tool.waitForExistence(timeout: 5), "no Tape in More tools")
        tool.tap()
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.75))
            .press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.75)))
        let strip = app.buttons["page.tape"].firstMatch
        XCTAssertTrue(strip.waitForExistence(timeout: 5), "the strip was not kept")
        XCTAssertEqual(strip.value as? String, "Covered")
        return (app, canvas, strip)
    }

    @MainActor
    private func holdTheStrip(_ app: XCUIApplication, _ canvas: XCUIElement, shows item: String) -> XCUIElement {
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.75)).press(forDuration: 0.8)
        let element = app.menuItems[item].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 5), "the strip's long press menu has no \(item)")
        return element
    }

    @MainActor
    func testTheStripsLongPressMenuPeelsCoversAllAndOpensColorAndPattern() throws {
        let (app, canvas, strip) = try openWithTape()

        // Covered: Peel, Peel all on this page, Color and pattern….
        let peel = holdTheStrip(app, canvas, shows: "Peel")
        XCTAssertTrue(app.menuItems["Peel all on this page"].firstMatch.exists, "no Peel all on this page")
        XCTAssertTrue(app.menuItems["Color and pattern…"].firstMatch.exists, "no Color and pattern…")
        peel.tap()
        XCTAssertTrue(wait { strip.value as? String == "Revealed" }, "Peel did not reveal the strip: \(strip.value ?? "")")

        // Peeled: Cover and Cover all on this page.
        sleep(1)
        _ = holdTheStrip(app, canvas, shows: "Cover")
        let coverAll = app.menuItems["Cover all on this page"].firstMatch
        XCTAssertTrue(coverAll.exists, "no Cover all on this page on a peeled strip")
        coverAll.tap()
        XCTAssertTrue(wait { strip.value as? String == "Covered" }, "Cover all did not cover the strip: \(strip.value ?? "")")

        // Color and pattern…: the tape's options at the strip.
        sleep(1)
        holdTheStrip(app, canvas, shows: "Color and pattern…").tap()
        let options = app.descendants(matching: .any)["tape.stylePopover"].firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 5), "Color and pattern… opened no tape options")
        XCTAssertTrue(app.buttons["tape.options"].firstMatch.exists, "the pattern and width menu is not in the options")
    }

    private func wait(_ condition: @escaping () -> Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter().wait(for: [expectation], timeout: 5) == .completed
    }
}
