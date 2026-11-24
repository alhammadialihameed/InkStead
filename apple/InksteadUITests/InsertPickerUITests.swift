// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// More tools › Insert: From Files and Video each open the file picker (PAG-17, PAG-27). Video
/// used to close the menu and open nothing: two `.fileImporter`s on one view, and SwiftUI shows
/// only one.
final class InsertPickerUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testFromFilesAndVideoBothOpenThePicker() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "never"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 30), "canvas not shown")
        for id in ["insert.files", "insert.video"] {
            let more = app.buttons["tool.more"].firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 5), "no More tools")
            more.tap()
            let item = app.buttons[id].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), "no \(id) in More tools")
            item.tap()
            // The system's document picker has a Cancel button of its own.
            let cancel = app.buttons["Cancel"].firstMatch
            XCTAssertTrue(cancel.waitForExistence(timeout: 10), "\(id) opened no file picker")
            cancel.tap()
            XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 5))
        }
    }
}
