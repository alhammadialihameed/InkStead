// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// #1229: on an iPhone, the first run's "From another device" opens Join a
/// library with the camera at the top, in view without scrolling.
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

        let camera = app.descendants(matching: .any)["sync.joinCamera"].firstMatch
        XCTAssertTrue(camera.waitForExistence(timeout: 10), "Join a library did not open on the camera")
        XCTAssertTrue(camera.isHittable, "the camera is not in view")
        XCTAssertLessThanOrEqual(camera.frame.maxY, app.frame.maxY, "the camera sits below the fold")
        let name = app.descendants(matching: .any)["sync.joinDeviceName"].firstMatch
        if name.exists {
            XCTAssertGreaterThan(name.frame.minY, camera.frame.minY, "the steps come before the camera")
        }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "join-camera-phone"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
