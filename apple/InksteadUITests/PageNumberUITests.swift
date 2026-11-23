// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The page number bottom right (PAG-09) and the title bar agree after a page is opened from
/// elsewhere: it said "1 / 4" while the title bar said "Page 2 of 4".
final class PageNumberUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testAPageOpenedFromTheStripShowsItsNumber() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "never"]
        app.launchArguments += UITestLaunch.fresh()
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 30), "canvas not shown")
        let second = app.buttons["strip.page.2"].firstMatch
        XCTAssertTrue(second.waitForExistence(timeout: 5), "no page 2 in the strip")
        second.tap()
        XCTAssertTrue(app.otherElements.matching(NSPredicate(format: "label == %@", "Page 2 of 4")).firstMatch.waitForExistence(timeout: 5))
        let number = app.staticTexts["editor.flowPageNumber"].firstMatch
        XCTAssertTrue(number.waitForExistence(timeout: 2), "no page number")
        XCTAssertEqual(number.label, "2 / 4")
    }
}
