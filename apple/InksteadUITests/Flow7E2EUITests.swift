// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 7 end to end, sync: Settings › Sync and devices → Same Wi-Fi only → Turn on → on → Turn off, on an iPad
/// (landscape) and an iPhone. Own server, own cloud and pairing need a server or an account; their screens are in the
/// sync UI tests.
final class Flow7E2EUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// Settings › Sync and devices → Same Wi-Fi only → Turn on → sync is on (status and Turn off) → Turn off again,
    /// so the next test starts with sync off. Own server, own cloud and pairing need a server or an account.
    @MainActor
    func testFlow7TurnSyncOnOverTheSameWiFi() {
        // The local network alert, if the system asks: Allow is its last button.
        addUIInterruptionMonitor(withDescription: "Local network") { alert in
            let buttons = alert.buttons
            guard buttons.count > 0 else { return false }
            buttons.element(boundBy: buttons.count - 1).tap()
            return true
        }
        let app = launch()
        openSettingsGroup(app, "settings.group.sync")

        let lan = app.buttons["sync.choose.lan"].firstMatch
        scrollTo(lan, in: app, anchor: "sync.")
        XCTAssertTrue(lan.waitForExistence(timeout: 5), "no Same Wi-Fi only: is sync off?")
        lan.tap()
        let start = app.buttons["sync.lan.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5), "the Same Wi-Fi page did not open")
        XCTAssertTrue(start.isEnabled, "Turn on waits for a device name")
        start.tap()

        let headline = app.staticTexts["sync.status.headline"].firstMatch
        XCTAssertTrue(headline.waitForExistence(timeout: 20), "sync did not turn on")
        XCTAssertFalse(headline.label.isEmpty)
        let turnOff = app.descendants(matching: .any)["sync.turnOff"].firstMatch
        scrollTo(turnOff, in: app, anchor: "sync.")
        XCTAssertTrue(turnOff.exists, "no Turn off sync on the sync page")

        // Off again: it asks first.
        turnOff.tap()
        let confirm = app.buttons["Turn off sync"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Turn off did not ask first")
        confirm.tap()
        XCTAssertTrue(headline.waitForNonExistence(timeout: 15), "sync stayed on")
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
        // The first tap after a launch can land while the bar is still settling and open nothing: once more then.
        let open = app.buttons["settings.open"].firstMatch
        let anyGroup = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "settings.group.")).firstMatch
        for _ in 0..<2 where !anyGroup.exists {
            open.tap()
            _ = anyGroup.waitForExistence(timeout: 5)
        }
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
            // The last of the page's elements on screen finds the list that holds the page (the first scrolls off
            // after one swipe; K6 iPad: Turn off sync never reached).
            let near = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@ AND NOT (identifier BEGINSWITH %@)", anchor, "settings.group."))
                .allElementsBoundByIndex.last(where: { $0.exists && $0.isHittable })
            // Drag in the grouped list's margin just before the rows, never on a row: a swipe that starts on a row
            // can tap it, and on an iPhone it opened "Move to another server", so Turn off sync was never reached.
            // (On an iPad the page's list runs under the sidebar, so its own edge is not free; the rows' is.)
            let center = near.map { CGPoint(x: $0.frame.midX, y: $0.frame.midY) }
            let list = center.flatMap { point in app.collectionViews.allElementsBoundByIndex.last { $0.frame.contains(point) } }
            if let near, let list {
                let x = max(list.frame.minX + 2, near.frame.minX - 8)
                let top = list.frame.minY + list.frame.height * 0.8
                let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: top))
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -list.frame.height * 0.45)))
            } else {
                app.swipeUp(velocity: .slow)
            }
            _ = element.waitForExistence(timeout: 1)
        }
    }
}
