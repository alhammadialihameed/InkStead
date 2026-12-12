// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 11 end to end, onboarding, on an iPad (landscape) and an iPhone: the prototype's order of steps from the
/// welcome to the first open and its tip, then Settings › General with the tips seen, Reset tips and Show the welcome
/// again. Step by step:
///
/// 1. Welcome (flow 1) → Get started.
/// 2. Library choice, Step 1 of 3: On this device is picked first; the other choices can be picked and back.
/// 3. Hand and pen, Step 2 of 3: Back and on again; Continue waits for a hand; No pen writes with the finger on the
///    practice strip, which draws and clears; Use a pen goes back (on the iPad with the double-tap row); a hand.
/// 4. Choose how to sync (flow 7), Step 3 of 3: a way names the button; Not now opens the library with its toast.
/// 5. First open: the welcome notebook, with the first tip: the pen line over the tray on the iPad, the lasso's tip on
///    the iPhone (its compact tray has no pen line).
/// 6. Settings › General: Show tips on, that tip among the tips seen, Reset tips, Show the welcome again.
///
/// Branches walked elsewhere: the hand kept in Settings and the strip in FirstRunUITests, each sync way's page in
/// FirstRunUITests and Flow7E2EUITests, the lasso tip in TipsUITests.
final class Flow11E2EUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testFlow11WelcomeToTheFirstNotebookAndBackFromSettings() {
        // Landscape on the iPad only: the iPhone app is portrait only.
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        // A first run with tips on and none seen, and no hand chosen before.
        app.launchArguments += UITestLaunch.fresh(firstRunDone: false, tips: true)
            + ["-ui.onboarding.completed", "NO", "-pen.writingHand", "", "-ui.tips.seen", "()"]
        UITestLaunch.silenceLogs(app)
        app.launch()

        // 1. Welcome.
        let start = app.buttons["onboarding.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 15), "the welcome did not show")
        XCTAssertTrue(app.descendants(matching: .any)["onboarding.promises"].firstMatch.exists, "no promises on the welcome")
        start.tap()

        // 2. Library choice: On this device is the recommended answer; a choice can be changed and changed back.
        let device = app.buttons["onboarding.device"].firstMatch
        XCTAssertTrue(device.waitForExistence(timeout: 5), "the library choice did not show")
        XCTAssertTrue(device.isSelected, "On this device is not picked first")
        XCTAssertTrue(app.staticTexts["Step 1 of 3"].exists)
        let folder = app.buttons["onboarding.folder"].firstMatch
        XCTAssertTrue(folder.exists, "no In a folder you choose")
        XCTAssertTrue(app.buttons["onboarding.pair"].firstMatch.exists, "no From another device")
        folder.tap()
        XCTAssertTrue(folder.isSelected, "In a folder you choose did not get picked")
        device.tap()
        XCTAssertTrue(device.isSelected)
        let next = app.buttons["onboarding.next"].firstMatch
        next.tap()

        // 3. Hand and pen: Back to the library choice and on again.
        let handNext = app.buttons["onboarding.handNext"].firstMatch
        XCTAssertTrue(handNext.waitForExistence(timeout: 5), "the hand step did not show")
        XCTAssertTrue(app.staticTexts["Step 2 of 3"].exists)
        app.buttons["onboarding.back"].firstMatch.tap()
        XCTAssertTrue(next.waitForExistence(timeout: 5), "Back did not go to the library choice")
        XCTAssertTrue(device.isSelected, "Back lost the library choice")
        next.tap()
        XCTAssertTrue(handNext.waitForExistence(timeout: 5))
        XCTAssertFalse(handNext.isEnabled, "Continue works before a hand is picked")

        // No pen: the finger writes on the practice strip, which clears; Use a pen goes back.
        let usePen = app.buttons["onboarding.usePen"].firstMatch
        let noPen = app.buttons["onboarding.noPen"].firstMatch
        if usePen.exists { usePen.tap() }
        XCTAssertTrue(noPen.waitForExistence(timeout: 3), "no No pen?")
        noPen.tap()
        XCTAssertTrue(usePen.waitForExistence(timeout: 3), "No pen did not switch to the finger")
        let strip = app.otherElements["onboarding.strip"].firstMatch
        XCTAssertTrue(strip.exists, "no practice strip")
        strip.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6))
            .press(forDuration: 0.1, thenDragTo: strip.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)))
        let clear = app.buttons["onboarding.clearStrip"].firstMatch
        XCTAssertTrue(clear.waitForExistence(timeout: 3), "the strip did not draw")
        clear.tap()
        XCTAssertFalse(clear.waitForExistence(timeout: 1), "Clear left the strip")
        usePen.tap()
        XCTAssertTrue(noPen.waitForExistence(timeout: 3), "Use a pen did not go back to the pen")
        if UIDevice.current.userInterfaceIdiom == .pad {
            // The pen's double-tap, as in Settings › Pen and handwriting (iPad, with the pen).
            XCTAssertTrue(app.descendants(matching: .any)["onboarding.doubleTap"].firstMatch.exists, "no double-tap row on the iPad")
        }
        let right = app.buttons["onboarding.hand.right"].firstMatch
        XCTAssertTrue(app.buttons["onboarding.hand.left"].firstMatch.exists, "no Left hand card")
        right.tap()
        XCTAssertTrue(right.isSelected, "Right hand did not get picked")
        XCTAssertTrue(handNext.isEnabled, "Continue stays off with a hand")
        handNext.tap()

        // 4. Choose how to sync: a way names the button; Not now leaves sync off.
        let notNow = app.buttons["onboarding.notNow"].firstMatch
        XCTAssertTrue(notNow.waitForExistence(timeout: 5), "the sync step did not show")
        XCTAssertTrue(app.staticTexts["Step 3 of 3"].exists)
        let server = app.buttons["onboarding.way.server"].firstMatch
        server.tap()
        XCTAssertTrue(server.isSelected)
        XCTAssertEqual(app.buttons["onboarding.continue"].firstMatch.label, "Connect a server")
        notNow.tap()

        // The toast expires before a collapsed sidebar can reveal Settings.
        let toast = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ OR label CONTAINS %@", "library.toast", "Sync stays off")).firstMatch
        XCTAssertTrue(toast.waitForExistence(timeout: 5), "no Sync stays off toast")

        XCTAssertTrue(settingsButton(app, timeout: 10), "the library did not open")

        // 5. First open: the welcome notebook, with its first tip. On the iPad the pen line over the tray; the
        // iPhone's compact tray has no pen line (NotebookEditorView: regular width only; b13 iPhone: no tip.pen), so
        // its first tip is the lasso's, when the lasso is first picked from the fan.
        PhoneLibrary.openNotebook(app)
        let firstTip: String
        if UIDevice.current.userInterfaceIdiom == .pad {
            firstTip = "pen"
            let line = app.descendants(matching: .any).matching(identifier: "tip.pen").firstMatch
            XCTAssertTrue(line.waitForExistence(timeout: 5), "the first tip (the pen line) did not show")
        } else {
            firstTip = "lasso"
            let fan = app.buttons["tool.fan"].firstMatch
            XCTAssertTrue(fan.waitForExistence(timeout: 10), "no pen button in the editor")
            fan.tap()
            let lasso = app.buttons["tool.lasso"].firstMatch
            XCTAssertTrue(lasso.waitForExistence(timeout: 5), "no lasso in the fan")
            lasso.tap()
            let tip = app.descendants(matching: .any).matching(identifier: "tip.lasso").firstMatch
            XCTAssertTrue(tip.waitForExistence(timeout: 5), "the first tip (the lasso's) did not show")
            let gotIt = app.buttons["tip.gotIt"].firstMatch
            if gotIt.exists { gotIt.tap() }
        }
        app.buttons["editor.back"].firstMatch.tap()

        // 6. Settings › General: tips on, the first tip seen, Reset tips, Show the welcome again.
        XCTAssertTrue(settingsButton(app, timeout: 10), "Settings is not in the library")
        app.buttons["settings.open"].firstMatch.tap()
        // On a phone Settings opens on its groups; on an iPad General is there already.
        let general = app.buttons["settings.group.general"].firstMatch
        if general.waitForExistence(timeout: 5) { general.tap() }
        let tips = app.descendants(matching: .any)["settings.tips"].firstMatch
        XCTAssertTrue(generalRow(tips, in: app), "no Show tips in General")
        // A switch reads "1" (UISwitch) or "On" (a SwiftUI toggle in its own style).
        XCTAssertTrue(["1", "On", "on"].contains(tips.value as? String ?? ""), "Show tips is not on: \(String(describing: tips.value))")
        let seen = app.descendants(matching: .any)["settings.tipsSeen.\(firstTip)"].firstMatch
        XCTAssertTrue(generalRow(seen, in: app), "the first tip (\(firstTip)) is not among the tips seen")
        let reset = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@", "settings.resetTips", "Reset tips")).firstMatch
        XCTAssertTrue(generalRow(reset, in: app), "no Reset tips")
        reset.tap()
        let none = app.descendants(matching: .any)["settings.tipsSeen.none"].firstMatch
        XCTAssertTrue(generalRow(none, in: app), "Reset tips left tips seen")
        let again = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label BEGINSWITH %@",
                                                     "settings.welcome", "Show the welcome again")).firstMatch
        XCTAssertTrue(generalRow(again, in: app), "no Show the welcome again")
        again.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5), "the welcome did not come back")
    }

    /// Settings, in the library: on an iPad the sidebar that holds it can be hidden.
    @MainActor
    private func settingsButton(_ app: XCUIApplication, timeout: TimeInterval) -> Bool {
        let settings = app.buttons["settings.open"].firstMatch
        if settings.waitForExistence(timeout: timeout), settings.isHittable { return true }
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
        } else {
            // On an iPhone Settings is on each tab's first screen, not on a list pushed over Notes (b14 iPhone: back
            // from the welcome notebook left All notes on screen, without Settings). Today's tab is a first screen.
            PhoneTabs.tab(app, 0).tap()
        }
        return settings.waitForExistence(timeout: 5) && settings.isHittable
    }

    /// Scrolls the General list (two columns on an iPad; it makes a row only once scrolled to) until `element` can
    /// be tapped, down first and then back up.
    @MainActor
    private func generalRow(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        if element.waitForExistence(timeout: 2), element.isHittable { return true }
        let list = app.collectionViews.containing(NSPredicate(format: "identifier == %@", "settings.language")).firstMatch
        let target: XCUIElement = list.exists ? list : app
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            target.swipeUp(velocity: .slow)
            _ = element.waitForExistence(timeout: 1)
        }
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            target.swipeDown(velocity: .slow)
            _ = element.waitForExistence(timeout: 1)
        }
        return element.exists && element.isHittable
    }
}
