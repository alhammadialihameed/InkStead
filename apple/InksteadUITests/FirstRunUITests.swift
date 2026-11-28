// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// UI-15 and flow 11: the first run takes four taps to the library (Get
/// started, Continue, Skip the hand, Not now), shows only once, and Settings ›
/// General shows it again. The hand step keeps the picked hand. Flow 7: the
/// last step is "Choose how to sync"; a dimmed way can't be picked, and the
/// button names the choice and opens what it needs.
final class FirstRunUITests: XCTestCase {
    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testFirstRunOpensTheLibraryAndComesBackFromSettings() throws {
        // (Settings is in the sidebar on an iPad, which portrait keeps collapsed: settingsButton opens it.)
        let app = XCUIApplication()
        // No hand chosen before (a run before this one may have picked one).
        app.launchArguments += UITestLaunch.fresh(firstRunDone: false) + ["-ui.onboarding.completed", "NO", "-pen.writingHand", ""]
        UITestLaunch.silenceLogs(app)
        app.launch()

        let start = app.buttons["onboarding.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 15), "the welcome did not show")
        start.tap()
        XCTAssertTrue(app.buttons["onboarding.device"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["onboarding.device"].firstMatch.isSelected, "On this device is the recommended answer")
        XCTAssertTrue(app.staticTexts["Step 1 of 3"].exists)
        app.buttons["onboarding.next"].firstMatch.tap()
        // Flow 11: Step 2 of 3, the hand and pen; Skip leaves it not set.
        let skip = app.buttons["onboarding.skip"].firstMatch
        XCTAssertTrue(skip.waitForExistence(timeout: 5), "the hand step did not show")
        XCTAssertTrue(app.staticTexts["Step 2 of 3"].exists)
        XCTAssertFalse(app.buttons["onboarding.handNext"].firstMatch.isEnabled, "Continue waits for a hand")
        skip.tap()
        let notNow = app.buttons["onboarding.notNow"].firstMatch
        XCTAssertTrue(notNow.waitForExistence(timeout: 5), "the sync step did not show")
        XCTAssertTrue(app.buttons["onboarding.continue"].firstMatch.exists)
        notNow.tap()

        XCTAssertTrue(settingsButton(app, timeout: 10), "the library did not open")
        XCTAssertFalse(app.buttons["onboarding.start"].exists)

        // Not again on the next launch.
        app.terminate()
        if let i = app.launchArguments.lastIndex(of: "-ui.onboarding.completed") {
            app.launchArguments.removeSubrange(i...i + 1)
        }
        app.launch()
        XCTAssertTrue(settingsButton(app, timeout: 15), "the library did not open again")
        XCTAssertFalse(app.buttons["onboarding.start"].waitForExistence(timeout: 2))

        // Settings › General › Show the welcome again.
        app.buttons["settings.open"].firstMatch.tap()
        // On a phone Settings opens on its groups: General first. On an iPad General is there already.
        let general = app.buttons["settings.group.general"].firstMatch
        if general.waitForExistence(timeout: 5) { general.tap() }
        // The row by its identifier, or by its name where the Form row carries the button (InkTapArea in a List).
        let again = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label BEGINSWITH %@",
                                                     "settings.welcome", "Show the welcome again")).firstMatch
        // Swipe the General list itself (two columns on an iPad); the list makes a row only when it scrolls into view.
        let generalList = app.collectionViews.containing(NSPredicate(format: "identifier == %@", "settings.language")).firstMatch
        for _ in 0..<6 where !(again.exists && again.isHittable) {
            let list: XCUIElement = generalList.exists ? generalList : app
            list.swipeUp()
        }
        XCTAssertTrue(again.waitForExistence(timeout: 5), "no Start the welcome tour again")
        again.tap()
        XCTAssertTrue(app.buttons["onboarding.start"].firstMatch.waitForExistence(timeout: 5), "the welcome did not come back")
    }

    /// The hand step: a hand is picked, the practice strip draws and clears,
    /// No pen switches to the finger, and the hand is in Settings afterwards.
    @MainActor
    func testHandStepKeepsTheHandAndTheStripDraws() throws {
        // Landscape on the iPad only: the iPhone app is portrait only, and a turned iPhone (the open Duo) only turns
        // the tests' coordinates and screenshots, then leaves the next tests turned too (run 4 on the open Duo).
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(firstRunDone: false) + ["-ui.onboarding.completed", "NO", "-pen.writingHand", ""]
        UITestLaunch.silenceLogs(app)
        app.launch()

        let start = app.buttons["onboarding.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 15), "the welcome did not show")
        start.tap()
        app.buttons["onboarding.next"].firstMatch.tap()
        let left = app.buttons["onboarding.hand.left"].firstMatch
        XCTAssertTrue(left.waitForExistence(timeout: 5), "the hand cards did not show")

        // An earlier run may have left drawing with the finger on: back to the pen first.
        let usePen = app.buttons["onboarding.usePen"].firstMatch
        if usePen.exists { usePen.tap() }
        app.buttons["onboarding.noPen"].firstMatch.tap()
        XCTAssertTrue(app.buttons["onboarding.usePen"].firstMatch.waitForExistence(timeout: 3), "No pen did not switch to the finger")
        let strip = app.otherElements["onboarding.strip"].firstMatch
        let a = strip.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6))
        a.press(forDuration: 0.1, thenDragTo: strip.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)))
        let clear = app.buttons["onboarding.clearStrip"].firstMatch
        XCTAssertTrue(clear.waitForExistence(timeout: 3), "the strip did not draw")
        clear.tap()
        XCTAssertFalse(clear.waitForExistence(timeout: 1))

        left.tap()
        XCTAssertTrue(left.isSelected)
        let next = app.buttons["onboarding.handNext"].firstMatch
        XCTAssertTrue(next.isEnabled)
        next.tap()
        let notNow = app.buttons["onboarding.notNow"].firstMatch
        XCTAssertTrue(notNow.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Step 3 of 3"].exists)
        notNow.tap()

        // Settings › Pen and handwriting shows the left hand.
        let settings = app.buttons["settings.open"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let pen = app.buttons["settings.group.pen"].firstMatch
        // The groups list makes only the rows on screen; on a short window (the open Duo) Pen and handwriting can
        // be below the fold (run 5c), so the list itself is dragged up until it shows.
        let groups = app.collectionViews.containing(.button, identifier: "settings.group.general").firstMatch
        for _ in 0..<5 where !(pen.waitForExistence(timeout: 1) && pen.isHittable) {
            if groups.exists { groups.swipeUp(velocity: .slow) } else { break }
        }
        XCTAssertTrue(pen.waitForExistence(timeout: 5), "no Pen and handwriting in Settings")
        pen.tap()
        let card = app.buttons["settings.hand.left"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "the Writing hand cards are missing")
        XCTAssertTrue(card.isSelected)
    }

    /// Flow 7, Choose A4: the four ways, Inkstead Sync dimmed, the button
    /// that names the choice, and Same Wi-Fi only going on to its page in
    /// Sync and devices with "Use same Wi-Fi only".
    @MainActor
    func testChooseHowToSyncOpensWhatTheWayNeeds() throws {
        // Landscape on the iPad only: the iPhone app is portrait only, and a turned iPhone (the open Duo) only turns
        // the tests' coordinates and screenshots, then leaves the next tests turned too (run 4 on the open Duo).
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(firstRunDone: false) + ["-ui.onboarding.completed", "NO", "-pen.writingHand", ""]
        UITestLaunch.silenceLogs(app)
        app.launch()

        let start = app.buttons["onboarding.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 15), "the welcome did not show")
        start.tap()
        app.buttons["onboarding.next"].firstMatch.tap()
        let skip = app.buttons["onboarding.skip"].firstMatch
        XCTAssertTrue(skip.waitForExistence(timeout: 5))
        skip.tap()

        XCTAssertTrue(app.staticTexts["Choose how to sync"].waitForExistence(timeout: 5))
        for way in ["inkstead", "cloud", "server", "lan"] {
            XCTAssertTrue(app.buttons["onboarding.way.\(way)"].firstMatch.exists, "\(way) is missing")
        }
        XCTAssertFalse(app.buttons["onboarding.way.inkstead"].firstMatch.isEnabled, "Inkstead Sync is not available yet")
        XCTAssertTrue(app.staticTexts["Every option is end-to-end encrypted. Nobody, including us, can read your notes."].exists)

        let server = app.buttons["onboarding.way.server"].firstMatch
        server.tap()
        XCTAssertTrue(server.isSelected)
        let next = app.buttons["onboarding.continue"].firstMatch
        XCTAssertEqual(next.label, "Connect a server")

        let lan = app.buttons["onboarding.way.lan"].firstMatch
        lan.tap()
        XCTAssertTrue(lan.isSelected)
        XCTAssertEqual(next.label, "Use same Wi-Fi only")
        next.tap()

        // Settings opens on Sync and devices › Same Wi-Fi, with its own button.
        let name = app.textFields["sync.lan.deviceName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 10), "the Same Wi-Fi page did not open")
        // On the closed Duo's small screen the button is below the fold, and the page's list makes it only once
        // scrolled to (run e5: the page was open with its name field, the button not yet in the tree).
        let use = app.buttons["sync.lan.start"].firstMatch
        // Scroll the page's own list (a collection view) with a press-and-drag on its empty middle, not on the name
        // field (run e6: swiping the first "sync.lan." element left the button unmade).
        let list = app.collectionViews.containing(.textField, identifier: "sync.lan.deviceName").firstMatch
        for _ in 0..<6 where !(use.exists && use.isHittable) {
            let target = list.exists ? list : app.collectionViews.firstMatch
            let from = target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            from.press(forDuration: 0.1, thenDragTo: target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
            _ = use.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(use.exists, "no Use Same Wi-Fi button on the Same Wi-Fi page")
    }
}

extension FirstRunUITests {
    /// Settings, in the library: on an iPad in portrait the sidebar that holds it starts collapsed (E3, iPad Air 11:
    /// the library was open with only Show Sidebar in the bar), so the sidebar is shown when Settings isn't there.
    @MainActor
    func settingsButton(_ app: XCUIApplication, timeout: TimeInterval) -> Bool {
        let settings = app.buttons["settings.open"].firstMatch
        if settings.waitForExistence(timeout: timeout), settings.isHittable { return true }
        LibraryTestSteps.showSidebar(app)
        return settings.waitForExistence(timeout: 5) && settings.isHittable
    }
}
