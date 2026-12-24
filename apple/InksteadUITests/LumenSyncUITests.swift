// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Sync and devices with its Lumen look (`-lumen.sync`, Debug builds), sync off: the "Sync is off" card, only the
/// routes this build has (Same Wi-Fi first, no hosted service while it isn't running), and the ways to join, with the
/// same identifiers as before.
final class LumenSyncUITests: XCTestCase {
    @MainActor
    func testHighContrastKeepsTheSyncStatus() throws {
        let app = LumenSyncSteps.launch(extra: ["-a11y.contrast", "on"])
        LumenSyncSteps.turnOnSameWiFi(app)
        defer { LumenSyncSteps.turnOff(app) }
        let status = app.staticTexts["sync.status.headline"].firstMatch
        XCTAssertFalse(status.label.isEmpty)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir)
                .appendingPathComponent("sync-high-contrast.png"))
        }
    }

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

    /// iCloud off on the device (#1259): the row says so, a tap says what to check, and once iCloud is on the
    /// explanation is gone and the row opens its page. A folder that isn't there yet stands in for iCloud that is off.
    @MainActor
    func testICloudThatIsOffSaysWhatToCheck() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("icloud-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = LumenSyncSteps.launch(extra: ["-icloud.testFolder", folder.path])

        let cloud = app.buttons["sync.choose.cloud"].firstMatch
        XCTAssertTrue(cloud.waitForExistence(timeout: 10), "no own cloud")
        // By its words: the group gives its own identifier to every row in it.
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "iCloud")).firstMatch
        for _ in 0..<4 where !cloud.isHittable { app.swipeUp(velocity: .slow) }
        cloud.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5), "no iCloud")
        for _ in 0..<4 where !row.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(row.label.contains("iCloud is off on this device or for Inkstead"), row.label)

        row.tap()
        let help = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "iCloud Drive is on")).firstMatch
        XCTAssertTrue(help.waitForExistence(timeout: 5), "a tap does not say what to check")
        try shoot(app, "icloud-off-help")

        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) || app.state == .runningBackgroundSuspended)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        app.activate()
        XCTAssertTrue(help.waitForNonExistence(timeout: 10), "the explanation stays while iCloud is on")
        XCTAssertFalse(row.label.contains("iCloud is off"), row.label)
        try shoot(app, "icloud-on-again")
        row.tap()
        XCTAssertTrue(app.buttons["sync.cloud.signIn"].firstMatch.waitForExistence(timeout: 5), "the row does not open its page")
    }

    /// A picture for review, only with SCREENSHOT_DIR.
    @MainActor
    private func shoot(_ app: XCUIApplication, _ name: String) throws {
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else { return }
        try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// Sync on in Lumen (design review 2): the page on the grouped canvas, Add a device with the wait on its own line,
    /// and on an iPhone the other device called a device, not a tablet. Sync goes off again at the end.
    @MainActor
    func testSyncOnAndAddADeviceInLumen() throws {
        let app = LumenSyncSteps.launch()
        LumenSyncSteps.turnOnSameWiFi(app)
        // The Devices section's row: the status card has its own only while up to date (a simulator is offline).
        LumenSyncSteps.openAddDevice(app)
        XCTAssertTrue(app.descendants(matching: .any)["sync.countdown"].firstMatch.waitForExistence(timeout: 15), "no countdown")
        if UIDevice.current.userInterfaceIdiom == .phone {
            XCTAssertTrue(app.staticTexts["Scan this code with your other device"].firstMatch.exists, "an iPhone says tablet")
            let step = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "on the new device"))
            XCTAssertTrue(step.firstMatch.exists, "step 1 says tablet on an iPhone")
        } else {
            XCTAssertTrue(app.staticTexts["Scan this code with your other tablet"].firstMatch.exists)
        }
        app.buttons["sync.addDevice.close"].firstMatch.tap()
        LumenSyncSteps.turnOff(app)
    }
}

/// The review pictures of Sync and devices in Lumen: off, on, and Add a device. Runs only with SCREENSHOT_DIR;
/// SCREENSHOT_THEME and SCREENSHOT_LANGUAGE choose the look and name the files.
final class LumenSyncShotsUITests: XCTestCase {
    private var outputDir: URL!
    private var theme = "light"
    private var language = "en"

    override func setUpWithError() throws {
        continueAfterFailure = false
        let environment = ProcessInfo.processInfo.environment
        guard let dir = environment["SCREENSHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("SCREENSHOT_DIR is not set: review pictures only")
        }
        outputDir = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        theme = environment["SCREENSHOT_THEME"] ?? "light"
        language = environment["SCREENSHOT_LANGUAGE"] ?? "en"
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
    }

    @MainActor
    func testCaptureSync() throws {
        let app = LumenSyncSteps.launch(language: language, extra: ["-lumen.settings", "-ui.theme", theme])
        XCTAssertTrue(app.descendants(matching: .any)["sync.off"].firstMatch.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        try capture("1-off", app)
        LumenSyncSteps.turnOnSameWiFi(app)
        Thread.sleep(forTimeInterval: 1.5)
        // The simulator can be offline. Only the up-to-date card has a second Add a device button.
        let status = app.descendants(matching: .any)["sync.status"].firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["sync.syncNow"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts["sync.status.headline"].firstMatch.label.isEmpty)
        try capture("2-on", app)
        LumenSyncSteps.openAddDevice(app)
        XCTAssertTrue(app.descendants(matching: .any)["sync.countdown"].firstMatch.waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 1)
        try capture("3-add", app)
        app.buttons["sync.addDevice.close"].firstMatch.tap()
        LumenSyncSteps.turnOff(app, language: language)
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let file = outputDir.appendingPathComponent("\(device)-\(theme)-\(language)-\(name).png")
        guard name == "3-add" else {
            try app.screenshot().pngRepresentation.write(to: file)
            return
        }
        // A live pairing code includes a secret. Never export it in review pictures.
        let code = app.descendants(matching: .any)["sync.qrCode"].firstMatch
        guard code.exists, !code.frame.isEmpty else { return XCTFail("No pairing code to mask") }
        let bounds = app.frame
        let image = app.screenshot().image
        let rect = code.frame.offsetBy(dx: -bounds.minX, dy: -bounds.minY).insetBy(dx: -3, dy: -3)
        let symbol = try XCTUnwrap(UIImage(systemName: "qrcode")?.withTintColor(.black, renderingMode: .alwaysOriginal))
        let masked = UIGraphicsImageRenderer(size: bounds.size).image { context in
            image.draw(in: CGRect(origin: .zero, size: bounds.size))
            UIColor.white.setFill()
            context.fill(rect)
            symbol.draw(in: rect.insetBy(dx: rect.width / 4, dy: rect.height / 4))
        }
        try XCTUnwrap(masked.pngData()).write(to: file)
    }
}

/// Steps to Sync and devices with the Lumen look, and Same Wi-Fi on and off (as Flow7E2EUITests).
enum LumenSyncSteps {
    @MainActor
    static func launch(language: String = "en", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(language: language) + ["-lumen.sync"] + extra
        UITestLaunch.silenceLogs(app)
        app.launch()
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 15) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "app did not start")
        let anyGroup = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "settings.group.")).firstMatch
        for _ in 0..<2 where !anyGroup.exists {
            settings.tap()
            _ = anyGroup.waitForExistence(timeout: 5)
        }
        let sync = app.buttons["settings.group.sync"].firstMatch
        // The extra AI row puts Sync below the first screen on smaller phones.
        for _ in 0..<5 where !(sync.exists && sync.isHittable) {
            if anyGroup.exists { anyGroup.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
        }
        XCTAssertTrue(sync.waitForExistence(timeout: 5), "no Sync and devices")
        sync.tap()
        return app
    }

    @MainActor
    static func turnOnSameWiFi(_ app: XCUIApplication) {
        let lan = app.buttons["sync.choose.lan"].firstMatch
        XCTAssertTrue(lan.waitForExistence(timeout: 10), "no Same Wi-Fi")
        for _ in 0..<4 where !lan.isHittable { app.swipeUp(velocity: .slow) }
        lan.tap()
        let start = app.buttons["sync.lan.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5), "the Same Wi-Fi page did not open")
        start.tap()
        XCTAssertTrue(app.staticTexts["sync.status.headline"].firstMatch.waitForExistence(timeout: 20), "sync did not turn on")
    }

    @MainActor
    static func openAddDevice(_ app: XCUIApplication) {
        let add = app.buttons["sync.addDevice"].firstMatch
        for _ in 0..<6 where !(add.exists && add.isHittable) {
            app.swipeUp(velocity: .slow)
            _ = add.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(add.exists, "no Add a device under Devices")
        add.tap()
    }

    @MainActor
    static func turnOff(_ app: XCUIApplication, language: String = "en") {
        let turnOff = app.descendants(matching: .any)["sync.turnOff"].firstMatch
        for _ in 0..<8 where !(turnOff.exists && turnOff.isHittable) {
            app.swipeUp(velocity: .slow)
            _ = turnOff.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(turnOff.exists && turnOff.isHittable)
        turnOff.tap()
        let confirm = app.buttons[language == "ar" ? "إيقاف المزامنة" : "Turn off sync"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.descendants(matching: .any)["sync.off"].firstMatch.waitForExistence(timeout: 10))
    }
}
