// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The owner's kept rows built in Flashcards and study (flow 6): timer presets, deck presets, the tape card's
/// Cover all and Question as text for handwriting that can't be read.
final class KeptStudyUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// Study timer: Stopwatch starts the stopwatch and shows as the running preset.
    @MainActor
    func testATimerPresetStartsItsPhase() throws {
        let app = launch()
        openStudy(app)
        tap(app.buttons["study.timer"], "no Study timer")
        let stopwatch = app.descendants(matching: .any)["timer.preset.stopwatch"].firstMatch
        XCTAssertTrue(stopwatch.waitForExistence(timeout: 5), "no Stopwatch preset")
        stopwatch.tap()
        XCTAssertTrue(waitUntil { stopwatch.isSelected || (stopwatch.value as? String) == "1" }, "the stopwatch is not running")
        tap(app.buttons["timer.stop"], "no Stop timer")
    }

    /// Deck presets: Two buttons is saved and shows when the sheet opens again.
    @MainActor
    func testDeckPresetsKeepTwoButtons() throws {
        let app = launch()
        openStudy(app)
        openPresets(app)
        let buttons = app.descendants(matching: .any)["presets.buttons"].firstMatch
        XCTAssertTrue(buttons.waitForExistence(timeout: 5), "no Rate with")
        tap(buttons.buttons.matching(NSPredicate(format: "label == %@", "Two buttons")).firstMatch, "no Two buttons")
        tap(app.buttons["presets.save"], "no Save")
        openPresets(app)
        let two = app.descendants(matching: .any)["presets.buttons"].buttons.matching(NSPredicate(format: "label == %@", "Two buttons")).firstMatch
        XCTAssertTrue(two.waitForExistence(timeout: 5) && two.isSelected, "Two buttons was not kept")
        tap(app.buttons["presets.revert"], "no Revert to defaults")
        let four = app.descendants(matching: .any)["presets.buttons"].buttons.matching(NSPredicate(format: "label == %@", "Four buttons")).firstMatch
        XCTAssertTrue(waitUntil { four.isSelected }, "Revert to defaults did not bring back Four buttons")
    }

    /// Tape: once a strip is peeled the card's button is Cover all, and it covers them again.
    @MainActor
    func testThePeeledTapeIsCoveredAgain() throws {
        let (app, canvas) = try openNotebook()
        tap(app.buttons["tool.more"], "no More tools")
        tap(app.buttons["tool.tape"], "no tape in More tools")
        drag(app, canvas, 0.3, 0.45, 0.55, 0.45)
        drag(app, canvas, 0.3, 0.6, 0.5, 0.6)
        tap(app.buttons["editor.tape"], "no Tape in the title bar")
        let button = app.buttons["tape.peelAll"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "no tape card")
        XCTAssertEqual(button.label, "Peel all")
        button.tap()
        XCTAssertTrue(waitUntil { button.label == "Cover all" }, "no Cover all after peeling: \(button.label)")
        button.tap()
        XCTAssertTrue(waitUntil { button.label == "Peel all" }, "Cover all did not cover the strips: \(button.label)")
    }

    /// Handwriting that can't be read: the card maker says so, and Question as text turns it into typing.
    @MainActor
    func testUnreadableHandwritingOffersQuestionAsText() throws {
        let (app, canvas) = try openNotebook()
        drag(app, canvas, 0.3, 0.2, 0.55, 0.22)
        tap(app.buttons["editor.lassoCards"], "no Lasso picks cards")
        EditorPage.point(app, canvas, 0.42, 0.21).tap()
        let unread = app.descendants(matching: .any)["card.unread"].firstMatch
        XCTAssertTrue(unread.waitForExistence(timeout: 15), "no can't-read line for a stroke that is no writing")
        tap(app.buttons["card.questionAsText"], "no Question as text")
        XCTAssertTrue(waitUntil { !unread.exists }, "the can't-read line stayed after Question as text")
    }

    // MARK: Steps

    @MainActor
    private func launch() -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed"] + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 15) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "the library did not show")
        return app
    }

    @MainActor
    private func openNotebook() throws -> (XCUIApplication, XCUIElement) {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the card makers are checked on iPad")
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always"] + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        EditorPage.openNewNotebook(app)
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "canvas not shown")
        return (app, canvas)
    }

    @MainActor
    private func drag(_ app: XCUIApplication, _ canvas: XCUIElement, _ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) {
        EditorPage.point(app, canvas, x0, y0).press(forDuration: 0.1, thenDragTo: EditorPage.point(app, canvas, x1, y1))
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
    }

    @MainActor
    private func openStudy(_ app: XCUIApplication) {
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            tap(SidebarList.row(app, "sidebar.study"), "no Study in the sidebar")
        } else {
            PhoneTabs.tab(app, "Study").tap()
        }
    }

    @MainActor
    private func openPresets(_ app: XCUIApplication) {
        tap(app.buttons["study.menu"], "no More in Study")
        tap(app.buttons["study.presets"], "no Deck presets in More")
        XCTAssertTrue(app.buttons["presets.save"].firstMatch.waitForExistence(timeout: 5), "the presets sheet did not open")
    }

    @MainActor
    private func tap(_ element: XCUIElement, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element.firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 10), message, file: file, line: line)
        target.tap()
    }

    @MainActor
    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
    }
}
