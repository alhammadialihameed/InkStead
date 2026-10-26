// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Captures the main screens as PNG files for review. Runs only when the
/// SCREENSHOT_DIR environment variable is set (in CI through
/// TEST_RUNNER_SCREENSHOT_DIR). The test does not switch the appearance: set it
/// first with `xcrun simctl ui <device> appearance light|dark`, and pass the same
/// name in SCREENSHOT_APPEARANCE for the file names. On iPad the PNG is stored
/// in portrait orientation even though the app runs in landscape.
final class ScreenshotUITests: XCTestCase {
    private var outputDir: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("SCREENSHOT_DIR is not set")
        }
        outputDir = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
    }

    @MainActor
    func testCaptureMainScreens() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
        }

        let app = XCUIApplication()
        app.launch()

        let settings = app.buttons["settings.open"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10), "settings button not found")
        sleep(1)
        try capture("library", app: app)

        settings.tap()
        let about = app.buttons["settings.about"].firstMatch
        XCTAssertTrue(about.waitForExistence(timeout: 5), "About row not found")
        about.tap()
        XCTAssertTrue(app.staticTexts["about.coreVersion"].firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        try capture("about", app: app)
    }

    @MainActor
    private func capture(_ name: String, app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let appearance = ProcessInfo.processInfo.environment["SCREENSHOT_APPEARANCE"] ?? "light"
        let shot = XCUIScreen.main.screenshot()

        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "\(device)-\(appearance)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)

        try shot.pngRepresentation.write(to: outputDir.appendingPathComponent("\(device)-\(appearance)-\(name).png"))
    }
}
