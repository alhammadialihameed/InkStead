// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Real menus that are open when the app lock comes on (UI-26): none may show or take a tap over the lock screen.
/// The app locks with its own lock screen when the test says so (`-applock.testLock`, debug builds); the system's
/// check isn't faked, so it stays locked.
final class AppLockMenuUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// SwiftUI's menu from a button.
    @MainActor
    func testTheNewMenuClosesWhenTheLockComesOn() {
        let app = launch()
        app.buttons["library.new"].firstMatch.tap()
        checkCloses(app.buttons.matching(NSPredicate(format: "identifier IN %@", ["new.notebook", "new.note"])).firstMatch,
                    "the New menu", in: app)
    }

    /// The menu of a long press on an item.
    @MainActor
    func testAnItemsMenuClosesWhenTheLockComesOn() {
        let app = launch()
        let item = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10), "the control: no notebook to press")
        item.press(forDuration: 1.3)
        checkCloses(app.buttons["item.export"].firstMatch, "the item's menu", in: app)
    }

    /// The menu of selected text.
    @MainActor
    func testTheSelectionsMenuClosesWhenTheLockComesOn() {
        let app = launch()
        LibraryTestSteps.newItem(app, "new.note").tap()
        let text = app.textViews["markdown.text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 10), "the control: the note did not open")
        text.tap()
        app.typeText("\nword")
        text.press(forDuration: 1.3)
        let choices = app.descendants(matching: .any).matching(NSPredicate(
            format: "label IN %@ AND elementType IN %@", ["Select", "Select All", "Copy", "Paste"],
            [XCUIElement.ElementType.menuItem.rawValue, XCUIElement.ElementType.button.rawValue]))
        checkCloses(choices.firstMatch, "the selection's menu", in: app)
    }

    @MainActor
    private func launch() -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments = UITestLaunch.fresh() + ["-applock.testLock", "YES"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        LibraryTestSteps.showAllNotes(app)
        XCTAssertTrue(app.buttons["library.new"].firstMatch.waitForExistence(timeout: 15), "the app did not start")
        return app
    }

    /// The control: `choice` shows, and stays until the lock comes on. Then the lock screen is in front and `choice`
    /// can't be tapped.
    @MainActor
    private func checkCloses(_ choice: XCUIElement, _ menu: String, in app: XCUIApplication) {
        XCTAssertTrue(choice.waitForExistence(timeout: 5), "the control: \(menu) did not open")
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        XCTAssertTrue(choice.exists && choice.isHittable, "the control: \(menu) closed by itself")

        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName("org.inkstead.test.lock" as CFString), nil, nil, true)
        let unlock = app.buttons["applock.unlock"].firstMatch
        XCTAssertTrue(unlock.waitForExistence(timeout: 10), "the control: the lock did not come on")
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "locked over \(menu)"
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertFalse(choice.exists && choice.isHittable, "\(menu) takes a tap over the lock")
        XCTAssertTrue(unlock.isHittable, "\(menu) is over the lock screen")
    }
}
