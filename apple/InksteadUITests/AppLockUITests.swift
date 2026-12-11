// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

final class AppLockUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testLockRemovesLibraryContentFromAccessibilityUntilUnlock() {
        checkLockRemovesLibraryContent(launch(["-demo.seed"]))
    }

    /// The same with Lumen Settings on (`-lumen.settings`): its lock cover is a new look only, and hides as much.
    @MainActor
    func testLumenLockCoverRemovesLibraryContentFromAccessibilityUntilUnlock() {
        let app = launch(["-demo.seed", "-lumen.settings"])
        checkLockRemovesLibraryContent(app)
        // The Lumen cover once more, for its quick note: off here, so Unlock is the only button.
        let unlock = returnToLockedApp(app)
        XCTAssertEqual(app.buttons.matching(identifier: "applock.quickNote").count, 0)
        XCTAssertTrue(unlock.isHittable)
        unlock.tap()
        XCTAssertTrue(unlock.waitForNonExistence(timeout: 10))
    }

    @MainActor
    private func checkLockRemovesLibraryContent(_ app: XCUIApplication) {
        LibraryTestSteps.showAllNotes(app)
        let addNote = app.buttons["library.new"].firstMatch
        let titles = app.buttons.matching(identifier: "library.note")
        let navigation = PhoneLibrary.usesTabletShell(app)
            ? SidebarList.row(app, "sidebar.allNotes")
            : app.tabBars.firstMatch
        XCTAssertTrue(addNote.waitForExistence(timeout: 10))
        XCTAssertTrue(titles.firstMatch.waitForExistence(timeout: 10))
        let title = titles.firstMatch.label
        XCTAssertFalse(title.isEmpty)
        let titleElements = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title))
        XCTAssertTrue(titleElements.firstMatch.exists)
        XCTAssertTrue(navigation.exists)

        let unlock = returnToLockedApp(app)
        XCTAssertTrue(app.staticTexts["Inkstead is locked"].exists)
        XCTAssertTrue(app.staticTexts["Your notes stay hidden until you unlock."].exists)
        XCTAssertTrue(unlock.isHittable)
        XCTAssertFalse(unlock.label.isEmpty)
        XCTAssertFalse(titles.firstMatch.exists)
        XCTAssertFalse(titleElements.firstMatch.exists)
        XCTAssertFalse(addNote.exists)
        XCTAssertFalse(navigation.exists)

        unlock.tap()
        XCTAssertTrue(unlock.waitForNonExistence(timeout: 10))
        XCTAssertTrue(titleElements.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(addNote.exists)
        XCTAssertTrue(navigation.exists)
    }

    @MainActor
    func testHardwareKeysCannotReachAnOpenEditorWhileLocked() throws {
        let app = launch()
        LibraryTestSteps.showAllNotes(app)
        LibraryTestSteps.newItem(app, "new.note").tap()
        let text = app.textViews["markdown.text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 10))
        text.tap()
        text.typeText("\nKeep this note")
        let before = try XCTUnwrap(text.value as? String)
        XCTAssertTrue(before.contains("Keep this note"), before)
        // Confirm key synthesis reaches the unlocked editor. The system may apply a typing suggestion.
        app.typeKey("q", modifierFlags: [])
        XCTAssertNotEqual(text.value as? String, before)
        text.typeText(" ")
        let original = try XCTUnwrap(text.value as? String)

        let unlock = returnToLockedApp(app)
        XCTAssertFalse(text.exists)
        XCTAssertFalse(app.buttons["markdown.back"].firstMatch.exists)

        // UIKit editing and formatting, SwiftUI template and mode commands, and ordinary typing.
        for key in ["a", "b", "z", "t", "e"] { app.typeKey(key, modifierFlags: .command) }
        app.typeKey(.delete, modifierFlags: [])
        app.typeKey("x", modifierFlags: [])
        XCTAssertTrue(unlock.isHittable)
        XCTAssertFalse(text.exists)

        unlock.tap()
        XCTAssertTrue(unlock.waitForNonExistence(timeout: 10))
        XCTAssertTrue(text.waitForExistence(timeout: 10))
        XCTAssertTrue(text.isHittable)
        XCTAssertEqual(text.value as? String, original)
        XCTAssertFalse(app.buttons["template.close"].firstMatch.exists)
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments = UITestLaunch.fresh() + extra + [
            "-privacy.appLock", #""{\"after\":0,\"on\":true,\"quickCapture\":false}""#,
            "-applock.fakeAuth", "YES", "-applock.skipAutomaticPrompt"
        ]
        UITestLaunch.silenceLogs(app)
        app.launch()
        let unlock = app.buttons["applock.unlock"].firstMatch
        XCTAssertTrue(unlock.waitForExistence(timeout: 15))
        XCTAssertTrue(unlock.wait(for: \.isHittable, toEqual: true, timeout: 10))
        unlock.tap()
        XCTAssertTrue(unlock.waitForNonExistence(timeout: 10))
        return app
    }

    @MainActor
    private func returnToLockedApp(_ app: XCUIApplication) -> XCUIElement {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) ||
                      app.wait(for: .runningBackgroundSuspended, timeout: 5))
        app.activate()
        let unlock = app.buttons["applock.unlock"].firstMatch
        XCTAssertTrue(unlock.waitForExistence(timeout: 15))
        return unlock
    }
}
