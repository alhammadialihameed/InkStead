// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 8 end to end, settings and app lock: Privacy → App lock → Preview lock screen → the lock screen at launch, on
/// an iPad (landscape) and an iPhone. Turning the lock on and unlocking need a passcode or Face ID, which the simulator
/// doesn't have.
final class Flow8E2EUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// Settings › Privacy → App lock is there → Preview lock screen and back → launched with the lock on, the lock
    /// screen covers the library. Turning the lock on and unlocking need a passcode or Face ID, which the simulator
    /// does not have.
    @MainActor
    func testFlow8SettingsAppLockPreviewAndLockScreen() {
        let app = launch()
        openSettingsGroup(app, "settings.group.privacy")

        let toggle = app.descendants(matching: .any)["applock.toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "no Lock Inkstead in Privacy")
        let preview = app.buttons["settings.lockPreview"].firstMatch
        scrollTo(preview, in: app, anchor: "applock.")
        XCTAssertTrue(preview.exists, "no Preview lock screen")
        preview.tap()
        let back = app.descendants(matching: .any)["lockPreview.back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), "the lock screen preview did not open")
        back.tap()
        XCTAssertTrue(back.waitForNonExistence(timeout: 5), "the preview stayed")
        app.buttons["settings.done"].firstMatch.tap()

        // The lock on (as the switch would leave it): the lock screen at launch, and nothing behind it reachable.
        app.terminate()
        app.launchArguments += ["-privacy.appLock", #""{\"after\":0,\"on\":true,\"quickCapture\":false}""#]
        app.launch()
        let unlock = app.buttons["applock.unlock"].firstMatch
        XCTAssertTrue(unlock.waitForExistence(timeout: 15), "the lock screen did not show")
        XCTAssertFalse(unlock.label.isEmpty, "Unlock has no label")
        // The library's Settings button, used above, is under the real lock: out of reach, for VoiceOver too.
        XCTAssertFalse(app.buttons["settings.open"].firstMatch.exists, "the library can be reached under the lock")
        // Unlock itself asks for the passcode or Face ID: not on the simulator.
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

    /// Opens Settings and the group `id`: beside the list on an iPad, pushed on a phone.
    @MainActor
    private func openSettingsGroup(_ app: XCUIApplication, _ id: String) {
        app.buttons["settings.open"].firstMatch.tap()
        let group = app.buttons[id].firstMatch
        // The groups are a List: rows past the bottom are made only once scrolled to. Swipe the list itself.
        for _ in 0..<6 where !(group.exists && group.isHittable) {
            let anchor = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "settings.group.")).firstMatch
            if anchor.exists { anchor.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
            _ = group.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(group.waitForExistence(timeout: 5), "\(id) is not in Settings")
        group.tap()
    }

    /// Scrolls the page holding an element whose identifier starts with `anchor` until `element` is hittable.
    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication, anchor: String) {
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            let near = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@ AND NOT (identifier BEGINSWITH %@)", anchor, "settings.group."))
                .firstMatch
            if near.exists { near.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
            _ = element.waitForExistence(timeout: 1)
        }
    }
}
