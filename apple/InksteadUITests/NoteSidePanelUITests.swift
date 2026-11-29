// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The note's side panel (f5-m12 "Listen to a note"): More › Listen in a notebook opens Listen beside the page on an
/// iPad (a sheet on an iPhone), and Close closes it.
final class NoteSidePanelUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testListenOpensBesideThePage() {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        PhoneLibrary.openNotebook(app)
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "canvas not shown")

        let more = app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        app.buttons["editor.listen"].firstMatch.tap()
        let panel = app.descendants(matching: .any)["listen.panel"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 5), "Listen did not open")
        if PhoneLibrary.usesTabletShell(app) {
            // Beside the page: the page is still there and to its side.
            XCTAssertTrue(canvas.exists, "the page went under the panel")
            XCTAssertGreaterThan(panel.frame.minX, canvas.frame.minX, "the panel is not beside the page")
        }
        app.buttons["listen.close"].firstMatch.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5), "Close did not close the panel")
    }
}
