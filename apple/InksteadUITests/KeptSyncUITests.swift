// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The owner's kept rows built in Sync (flow 7): a device's details page, and Diagnostics › Recent notices.
/// Sync goes on through Same Wi-Fi only with a demo device asking to join (as SyncDevicesUITests), and off at the end.
final class KeptSyncUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// Device details: this device's page names its kind.
    @MainActor
    func testThisDevicesDetailsShowItsKind() {
        let app = turnOnSync()
        let this = app.descendants(matching: .any)["sync.device.this"].firstMatch
        scrollTo(this, in: app)
        tap(this, "this device is not under Devices")
        XCTAssertTrue(app.descendants(matching: .any)["device.header"].firstMatch.waitForExistence(timeout: 5), "no device page")
        let kind = UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
        XCTAssertTrue(app.staticTexts[kind].firstMatch.waitForExistence(timeout: 5), "the kind is not \(kind)")
        XCTAssertFalse(app.buttons["device.revoke"].firstMatch.exists, "this device offers to revoke itself")
        tap(app.navigationBars.buttons["BackButton"], "no Back")
        turnOffSync(app)
    }

    /// Recent notices: the device that asked to join is listed, and opens as it was shown.
    @MainActor
    func testDiagnosticsListsTheJoinRequest() {
        let app = turnOnSync()
        let diagnostics = app.descendants(matching: .any)["sync.diagnostics"].firstMatch
        scrollTo(diagnostics, in: app)
        tap(diagnostics, "no Diagnostics")
        let notice = app.descendants(matching: .any).matching(identifier: "diagnostics.notice")
            .matching(NSPredicate(format: "label CONTAINS %@", "Lab iPhone")).firstMatch
        scrollTo(notice, in: app)
        XCTAssertTrue(notice.waitForExistence(timeout: 10), "the join request is not among the recent notices")
        notice.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5) || app.staticTexts["Lab iPhone asked to join"].exists,
                      "the notice did not open")
        if app.alerts.firstMatch.exists { app.alerts.firstMatch.buttons.firstMatch.tap() }
        tap(app.navigationBars.buttons["BackButton"], "no Back")
        turnOffSync(app)
    }

    // MARK: Steps

    @MainActor
    private func turnOnSync() -> XCUIApplication {
        addUIInterruptionMonitor(withDescription: "Local network") { alert in
            let buttons = alert.buttons
            guard buttons.count > 0 else { return false }
            buttons.element(boundBy: buttons.count - 1).tap()
            return true
        }
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.joinRequest"] + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 10) { LibraryTestSteps.showSidebar(app) }
        tap(settings, "app did not start")
        let group = app.buttons["settings.group.sync"].firstMatch
        for _ in 0..<6 where !(group.exists && group.isHittable) {
            let anchor = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "settings.group.")).firstMatch
            if anchor.exists { anchor.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
            _ = group.waitForExistence(timeout: 1)
        }
        tap(group, "no Sync and devices in Settings")
        let lan = app.buttons["sync.choose.lan"].firstMatch
        scrollTo(lan, in: app)
        tap(lan, "no Same Wi-Fi only: is sync off?")
        tap(app.buttons["sync.lan.start"], "the Same Wi-Fi page did not open")
        // The demo device asks; closed without an answer it waits under Devices.
        if app.buttons["sync.addDevice.close"].firstMatch.waitForExistence(timeout: 20) {
            app.buttons["sync.addDevice.close"].firstMatch.tap()
        }
        return app
    }

    @MainActor
    private func turnOffSync(_ app: XCUIApplication) {
        let turnOff = app.descendants(matching: .any)["sync.turnOff"].firstMatch
        scrollTo(turnOff, in: app)
        guard turnOff.exists else { return }
        turnOff.tap()
        let confirm = app.buttons["Turn off sync"].firstMatch
        if confirm.waitForExistence(timeout: 5) { confirm.tap() }
    }

    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            app.swipeUp(velocity: .slow)
            _ = element.waitForExistence(timeout: 1)
        }
    }

    @MainActor
    private func tap(_ element: XCUIElement, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element.firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 10), message, file: file, line: line)
        target.tap()
    }
}
