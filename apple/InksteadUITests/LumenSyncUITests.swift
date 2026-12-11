// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Sync and devices with its Lumen look (`-lumen.sync`, Debug builds), sync off: the "Sync is off" card, only the
/// routes this build has (Same Wi-Fi first, no hosted service while it isn't running), and the ways to join, with the
/// same identifiers as before.
final class LumenSyncUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testSyncOffShowsTheRoutesThisBuildHas() throws {
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh() + ["-lumen.sync"]
        UITestLaunch.silenceLogs(app)
        app.launch()

        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 15) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "app did not start")
        settings.tap()
        let syncGroup = app.buttons["settings.group.sync"].firstMatch
        XCTAssertTrue(syncGroup.waitForExistence(timeout: 5))
        syncGroup.tap()

        XCTAssertTrue(app.descendants(matching: .any)["sync.off"].firstMatch.waitForExistence(timeout: 5), "no Sync is off card")
        let lan = app.descendants(matching: .any)["sync.choose.lan"].firstMatch
        let server = app.descendants(matching: .any)["sync.choose.server"].firstMatch
        XCTAssertTrue(lan.exists, "no Same Wi-Fi")
        XCTAssertTrue(server.exists, "no own server")
        XCTAssertLessThan(lan.frame.minY, server.frame.minY, "Same Wi-Fi comes first")
        XCTAssertFalse(app.descendants(matching: .any)["sync.choose.inkstead"].firstMatch.exists, "a route the app has not")
        XCTAssertTrue(app.buttons["sync.join"].firstMatch.exists, "no way to join")
    }
}
