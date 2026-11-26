// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Masking tape in the iPad editor (docs/spec/tools/tape.md T2): a finger tap reveals a strip,
/// a second tap covers it again, also in read mode. VoiceOver's value says which ("Covered",
/// "Revealed"). The simulator has no Apple Pencil, so the pen tap is a device check.
final class TapeUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// Opens the welcome notebook and lays one strip low on the page, where there is only paper.
    @MainActor
    private func openWithTape() throws -> (XCUIApplication, XCUIElement, XCUIElement) {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always", "-canvas.tapeFreehand", "NO"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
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

    private func tapTheStrip(_ canvas: XCUIElement) {
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.75)).tap()
    }

    @MainActor
    func testAFingerTapRevealsAndASecondTapCovers() throws {
        let (_, canvas, strip) = try openWithTape()
        tapTheStrip(canvas)
        XCTAssertTrue(wait { strip.value as? String == "Revealed" }, "a tap did not reveal the strip: \(strip.value ?? "")")
        // Past the double tap window, so this is a second single tap.
        sleep(1)
        tapTheStrip(canvas)
        XCTAssertTrue(wait { strip.value as? String == "Covered" }, "a second tap did not cover it: \(strip.value ?? "")")
    }

    @MainActor
    func testATapRevealsTapeInReadMode() throws {
        let (app, canvas, strip) = try openWithTape()
        app.buttons["editor.more"].firstMatch.tap()
        let read = app.buttons["editor.readMode"].firstMatch
        XCTAssertTrue(read.waitForExistence(timeout: 5), "no Read mode in More")
        read.tap()
        let before = strokes(canvas)
        tapTheStrip(canvas)
        XCTAssertTrue(wait { strip.value as? String == "Revealed" }, "a tap in read mode did not reveal the strip")
        sleep(1)
        tapTheStrip(canvas)
        XCTAssertTrue(wait { strip.value as? String == "Covered" }, "a second tap in read mode did not cover it")
        XCTAssertEqual(strokes(canvas), before, "read mode drew")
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
