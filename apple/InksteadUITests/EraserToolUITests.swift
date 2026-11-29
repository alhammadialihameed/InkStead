// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The eraser in the iPad editor (docs/spec/tools/eraser.md): tapping the active eraser switches
/// its mode (T2), one motion across three strokes is one undo (T3), and Clear page asks first and
/// is one undo (T7). The simulator has no Apple Pencil, so fingers draw and erase (PEN-04 "always").
final class EraserToolUITests: XCTestCase {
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
        // Portrait: the strokes below land on empty paper of the welcome page.
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always"]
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

    @MainActor
    func testTappingTheActiveEraserTogglesTheMode() throws {
        let (app, _) = try openNotebook()
        let eraser = app.buttons["tool.eraser"].firstMatch
        XCTAssertTrue(eraser.waitForExistence(timeout: 5), "no eraser on the toolbar")
        eraser.tap()
        XCTAssertTrue(wait { eraser.isSelected }, "the eraser is not the tool in hand")
        XCTAssertEqual(eraser.value as? String, "Precise")
        let mode = app.otherElements["eraser.mode"].firstMatch
        XCTAssertTrue(mode.waitForExistence(timeout: 5), "no eraser mode in the tray")
        XCTAssertTrue(mode.buttons["Precise"].isSelected)

        eraser.tap()
        XCTAssertTrue(wait { (eraser.value as? String) == "Whole stroke" }, "the button still says \(eraser.value ?? "")")
        XCTAssertTrue(mode.buttons["Whole stroke"].isSelected, "the tray did not follow")
        eraser.tap()
        XCTAssertTrue(wait { (eraser.value as? String) == "Precise" }, "a third tap did not switch back")
    }

    @MainActor
    func testOneMotionAcrossThreeStrokesIsOneUndo() throws {
        let (app, canvas) = try openNotebook()
        let before = strokes(canvas)
        for y in [0.7, 0.75, 0.8] { drag(canvas, from: CGVector(dx: 0.3, dy: y), to: CGVector(dx: 0.6, dy: y)) }
        XCTAssertTrue(wait { self.strokes(canvas) == before + 3 }, "three strokes were not kept: \(strokes(canvas))")

        app.buttons["tool.eraser"].firstMatch.tap()
        // Precise: down through the middle of all three, each cut in two.
        drag(canvas, from: CGVector(dx: 0.45, dy: 0.66), to: CGVector(dx: 0.45, dy: 0.84))
        XCTAssertTrue(wait { self.strokes(canvas) == before + 6 }, "the motion did not cut all three: \(strokes(canvas))")
        Thread.sleep(forTimeInterval: 0.5)
        app.buttons["editor.undo"].firstMatch.tap()
        XCTAssertTrue(wait { self.strokes(canvas) == before + 3 }, "one undo did not bring back all three: \(strokes(canvas))")
    }

    @MainActor
    func testClearPageAsksFirstAndIsOneUndo() throws {
        let (app, canvas) = try openNotebook()
        for y in [0.7, 0.75] { drag(canvas, from: CGVector(dx: 0.3, dy: y), to: CGVector(dx: 0.6, dy: y)) }
        let drawn = strokes(canvas)
        XCTAssertGreaterThan(drawn, 0)

        app.buttons["tool.eraser"].firstMatch.tap()
        func openClearPage() {
            app.buttons["eraser.filter"].firstMatch.tap()
            let clear = app.buttons["eraser.eraseAll"].firstMatch
            XCTAssertTrue(clear.waitForExistence(timeout: 5), "no Clear page in the eraser menu")
            XCTAssertTrue(clear.label.hasPrefix("Clear page"), clear.label)
            clear.tap()
            XCTAssertTrue(app.buttons["eraser.confirmErase"].firstMatch.waitForExistence(timeout: 5), "Clear page did not ask first")
        }

        // Cancel leaves the page as it was.
        openClearPage()
        let dismiss = app.otherElements["PopoverDismissRegion"].firstMatch
        if dismiss.exists { dismiss.tap() } else { app.buttons["Cancel"].firstMatch.tap() }
        XCTAssertTrue(wait { !app.buttons["eraser.confirmErase"].firstMatch.exists }, "the confirmation stayed")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertEqual(strokes(canvas), drawn, "Cancel changed the page")

        // Erase clears it; one undo brings everything back.
        openClearPage()
        app.buttons["eraser.confirmErase"].firstMatch.tap()
        XCTAssertTrue(wait { self.strokes(canvas) == 0 }, "the page is not clear: \(strokes(canvas))")
        app.buttons["editor.undo"].firstMatch.tap()
        XCTAssertTrue(wait { self.strokes(canvas) == drawn }, "one undo did not restore the page: \(strokes(canvas))")
    }

    @MainActor
    private func drag(_ canvas: XCUIElement, from: CGVector, to: CGVector) {
        EditorPage.point(canvas, from.dx, from.dy).press(forDuration: 0.05, thenDragTo: EditorPage.point(canvas, to.dx, to.dy))
    }

    private func wait(_ condition: @escaping () -> Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter().wait(for: [expectation], timeout: 5) == .completed
    }

    private func strokes(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        // A page with ink reads "N strokes…"; an empty page reads "Empty page", in any language.
        if let count = Int(value.split(separator: " ").first ?? "") { return count }
        return value.isEmpty ? -1 : 0
    }
}
