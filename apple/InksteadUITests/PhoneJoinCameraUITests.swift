// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// #1229: on an iPhone, the first run's "From another device" opens Join a
/// library with the camera (or, without one, the typed code) at the top, in
/// view without scrolling.
final class PhoneJoinCameraUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "the camera's place is checked on an iPhone")
    }

    @MainActor
    func testFromAnotherDeviceOpensTheCameraFirst() throws {
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(firstRunDone: false)
            + ["-ui.onboarding.completed", "NO", "-pen.writingHand", "", "-lumen.all"]
        UITestLaunch.silenceLogs(app)
        app.launch()

        let start = app.buttons["onboarding.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 15), "the welcome did not show")
        start.tap()
        let pair = app.buttons["onboarding.pair"].firstMatch
        XCTAssertTrue(pair.waitForExistence(timeout: 5), "From another device is missing")
        pair.tap()
        let skip = app.buttons["onboarding.skip"].firstMatch
        XCTAssertTrue(skip.waitForExistence(timeout: 5), "the hand step did not show")
        skip.tap()

        // The camera where there is one; a simulator has none, so the typed code takes its place at the top.
        let camera = app.descendants(matching: .any)["sync.joinCamera"].firstMatch
        let firstWord = app.textFields["sync.word.1"].firstMatch
        let code = camera.waitForExistence(timeout: 10) ? camera : firstWord
        XCTAssertTrue(code.waitForExistence(timeout: 5), "Join a library did not open on the camera or the typed code")
        XCTAssertTrue(code.isHittable, "the camera or the typed code is not in view")
        let name = app.descendants(matching: .any)["sync.joinDeviceName"].firstMatch
        if name.exists {
            XCTAssertGreaterThan(name.frame.minY, code.frame.minY, "the steps come before the camera")
        }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "join-camera-phone"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
