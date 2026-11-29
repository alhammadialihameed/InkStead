// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Encrypted notes and locked notebooks on Apple (docs/release/states.md, flow 8 `enc-unlock-wrong`). The library is
/// the `-demo.encrypted` seed (DemoContent.seedEncrypted): encrypted notes with the password "inkstead", locked, an
/// encrypted note "Diary" and a notebook "Private journal" with a lock.
final class StatesEncryptedUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// `enc-unlock-wrong`: a wrong password says so and empties the field; the right one opens the note.
    @MainActor
    func testAWrongPasswordSaysSoAndTheRightOneOpensTheNote() throws {
        let app = launch()
        LibraryTestSteps.showAllNotes(app)
        let diary = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "library.note", "Diary")).firstMatch
        reveal(diary, in: app)
        XCTAssertTrue(diary.waitForExistence(timeout: 10), "the encrypted note is not in the library")
        diary.tap()

        let field = app.descendants(matching: .any)["lock.password"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "the note did not ask for the password")
        field.tap()
        field.typeText("wrong")
        app.buttons["lock.unlock"].firstMatch.tap()
        let error = app.descendants(matching: .any)["lock.error"].firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 10), "no line saying the password was wrong")
        XCTAssertTrue(error.label.contains("Wrong password"), error.label)

        field.tap()
        field.typeText("inkstead")
        app.buttons["lock.unlock"].firstMatch.tap()
        XCTAssertTrue(app.buttons["markdown.back"].firstMatch.waitForExistence(timeout: 15), "the right password did not open the note")
    }

    /// A notebook with a lock asks before it opens: Face ID or the passcode, which a simulator without a passcode
    /// can't give, so it stays closed (flow 2, Locked).
    @MainActor
    func testALockedNotebookStaysClosedUntilUnlocked() throws {
        let app = launch()
        LibraryTestSteps.showAllNotes(app)
        let journal = app.buttons.matching(NSPredicate(format: "identifier == %@ AND (label CONTAINS %@ OR label CONTAINS %@)",
                                                       "library.notebook", "Private journal", "Locked notebook")).firstMatch
        reveal(journal, in: app)
        XCTAssertTrue(journal.waitForExistence(timeout: 10), "the locked notebook is not in the library")
        journal.tap()
        sleep(2)
        XCTAssertFalse(app.descendants(matching: .any)["editor.canvas"].firstMatch.exists, "the locked notebook opened without unlocking")
    }

    // MARK: Steps

    @MainActor
    private func launch() -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.encrypted"] + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 15) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "the library did not show")
        return app
    }

    /// Scrolls All notes until `element` is there.
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        let column = app.scrollViews.containing(NSPredicate(format: "identifier BEGINSWITH 'library.'")).firstMatch
        for _ in 0..<8 {
            if element.waitForExistence(timeout: 1), element.isHittable { break }
            if column.exists { column.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
        }
    }
}
