// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Devices in Settings › Sync and devices (Ali's beta: "I can't add another device or see whether it was added"): this
/// device in the list as "This iPad"/"This iPhone", and a device that asked to join waiting there until answered.
/// The asking device is the `-demo.joinRequest` seed (DemoJoinRequest); sync is turned on over the same Wi-Fi, which
/// the simulator can do. On an iPad (landscape), an iPhone and the open Duo.
final class SyncDevicesUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testThisDeviceIsListedAndAWaitingDeviceCanBeAnswered() {
        addUIInterruptionMonitor(withDescription: "Local network") { alert in
            let buttons = alert.buttons
            guard buttons.count > 0 else { return false }
            buttons.element(boundBy: buttons.count - 1).tap()
            return true
        }
        let app = launch(["-demo.joinRequest"])
        openSyncSettings(app)
        let lan = app.buttons["sync.choose.lan"].firstMatch
        scrollTo(lan, in: app)
        XCTAssertTrue(lan.waitForExistence(timeout: 5), "no Same Wi-Fi only: is sync off?")
        lan.tap()
        let start = app.buttons["sync.lan.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5), "the Same Wi-Fi page did not open")
        start.tap()

        // The question comes on its own once sync is on: the device's name and the six digits.
        let accept = app.buttons["sync.acceptDevice"].firstMatch
        XCTAssertTrue(accept.waitForExistence(timeout: 20), "no question about the waiting device")
        XCTAssertTrue(accept.label.contains("Lab iPhone"), accept.label)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Lab iPhone")).firstMatch.exists,
                      "the question does not name the device")
        // Closed without an answer: it waits under Devices.
        app.buttons["sync.addDevice.close"].firstMatch.tap()
        XCTAssertTrue(accept.waitForNonExistence(timeout: 5), "the question stayed open")

        let waiting = app.descendants(matching: .any)["sync.waitingDevice"].firstMatch
        scrollTo(waiting, in: app)
        XCTAssertTrue(waiting.waitForExistence(timeout: 10), "no Waiting for you row under Devices")
        XCTAssertTrue(waiting.label.contains("Lab iPhone wants to join"), waiting.label)
        let thisDevice = UIDevice.current.userInterfaceIdiom == .pad ? "This iPad" : "This iPhone"
        // By its words anywhere in the row: the row can read as one element ("My iPad, This iPad").
        let listed = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", thisDevice)).firstMatch
        XCTAssertTrue(listed.exists, "\(thisDevice) is not in Devices")

        // From the row: the same question; Not mine answers it, and the row goes.
        waiting.tap()
        let reject = app.buttons["sync.rejectDevice"].firstMatch
        XCTAssertTrue(reject.waitForExistence(timeout: 5), "the row did not open the question")
        reject.tap()
        let close = app.buttons["sync.addDevice.close"].firstMatch
        if close.waitForExistence(timeout: 3) { close.tap() }
        XCTAssertTrue(waiting.waitForNonExistence(timeout: 10), "the device still waits after Not mine")
        XCTAssertTrue(listed.exists, "\(thisDevice) left Devices")

        // With sync on, this device can still join the library of another one (#1229).
        let join = app.descendants(matching: .any)["sync.join"].firstMatch
        scrollTo(join, in: app)
        XCTAssertTrue(join.waitForExistence(timeout: 5) && join.isHittable, "no Join a library row with sync on")

        // Off again, so the next test starts with sync off.
        let turnOff = app.descendants(matching: .any)["sync.turnOff"].firstMatch
        scrollTo(turnOff, in: app)
        turnOff.tap()
        let confirm = app.buttons["Turn off sync"].firstMatch
        if confirm.waitForExistence(timeout: 5) { confirm.tap() }
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += extra + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        // Settings is in the sidebar in the tablet shell, which can be hidden.
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 10) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "app did not start")
        return app
    }

    /// Settings › Sync and devices: beside the list on an iPad, pushed on a phone.
    @MainActor
    private func openSyncSettings(_ app: XCUIApplication) {
        app.buttons["settings.open"].firstMatch.tap()
        let group = app.buttons["settings.group.sync"].firstMatch
        for _ in 0..<6 where !(group.exists && group.isHittable) {
            let anchor = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "settings.group.")).firstMatch
            if anchor.exists { anchor.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
            _ = group.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(group.waitForExistence(timeout: 5), "no Sync and devices in Settings")
        group.tap()
    }

    /// Scrolls the sync page until `element` is hittable.
    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            // The last of the page's elements on screen: the first scrolls off after one swipe, and a swipe on it
            // then moves nothing (K6 iPad: Turn off sync never reached, as in Flow7E2E).
            // A drag on the page by place, not a swipe on a row: a slow swipe on the last row tapped it (train 6
            // part 10, iPhone: Move to another server opened and Turn off sync was never reached).
            let window = app.windows.firstMatch
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))
            _ = element.waitForExistence(timeout: 1)
        }
    }
}
