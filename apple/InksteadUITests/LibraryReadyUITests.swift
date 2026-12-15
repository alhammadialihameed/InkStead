// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 1 `ready` (decision 7, 2026-11-26): after the first run made a new library, "Your library is ready." is a
/// success banner at the top of the library home, above the notebooks, and Got it hides it. On an iPad and on an
/// iPhone (All notes).
final class LibraryReadyUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testTheReadyBannerIsOnTopAndGotItHidesIt() {
        let app = XCUIApplication()
        // The banner on: the launch's `-library.readyCard NO` turned to YES.
        var arguments = UITestLaunch.fresh()
        if let at = arguments.firstIndex(of: "-library.readyCard"), at + 1 < arguments.count { arguments[at + 1] = "YES" }
        app.launchArguments += arguments
        app.launchArguments += ["-lumen.fresh"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneLibrary.showNotes(app)
            app.buttons["notes.allNotes"].firstMatch.tap()
        }

        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 15), "no notebook in All notes")
        let banner = app.descendants(matching: .any).matching(identifier: "library.ready").firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 5), "no ready banner on the library home")
        XCTAssertTrue(app.staticTexts["Your library is ready."].firstMatch.exists, "the banner does not say the library is ready")
        XCTAssertLessThan(banner.frame.maxY, notebook.frame.minY + 1, "the banner is not above the notebooks: \(banner.frame), \(notebook.frame)")
        // The sample's buttons left the card for its item menu.
        XCTAssertFalse(app.buttons["library.ready.openSample"].exists, "Open the sample is still in the banner")

        let gotIt = app.buttons["Got it"].firstMatch
        XCTAssertTrue(gotIt.exists, "no Got it in the banner")
        XCTAssertGreaterThanOrEqual(gotIt.frame.height, 44 - 0.01, "Got it is \(gotIt.frame.height) pt high")
        gotIt.tap()
        XCTAssertTrue(banner.waitForNonExistence(timeout: 5), "Got it did not hide the banner")
        XCTAssertTrue(notebook.exists, "the notebooks went with the banner")
    }
}
