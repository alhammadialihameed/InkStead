// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 7, Pair A3 on the new device (SYN-06 step 10): Join a library on a
/// tablet without a camera asks for six numbered words and the server
/// address. A word that is not on the list is marked, and Pair waits for
/// all six and the address. (Spreading pasted words over the fields is in
/// SyncTests.)
final class SyncWordsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testSixWordsAreTypedIntoNumberedFields() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the join board is checked on iPad")
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()

        let settings = app.buttons["settings.open"].firstMatch
        // On the sidebar's card, which an iPad in portrait keeps hidden until shown (K6 iPad: "app did not start").
        if !settings.waitForExistence(timeout: 15) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "app did not start")
        settings.tap()
        let syncGroup = app.buttons["settings.group.sync"].firstMatch
        XCTAssertTrue(syncGroup.waitForExistence(timeout: 5))
        syncGroup.tap()
        let join = app.buttons["sync.join"].firstMatch
        XCTAssertTrue(join.waitForExistence(timeout: 5), "Join a library missing: is sync off?")
        join.tap()

        // A simulator has no camera, so the words show at once.
        let first = app.textFields["sync.word.1"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5), "no word fields")
        let pair = app.buttons["sync.pair"].firstMatch
        XCTAssertFalse(pair.isEnabled)

        for (index, word) in ["acid", "bacon", "cider", "quiet", "lunar", "seven"].enumerated() {
            let field = app.textFields["sync.word.\(index + 1)"].firstMatch
            field.tap()
            field.typeText(word)
        }
        app.textFields["sync.joinServer"].firstMatch.tap()
        let typed = (1...6).map { app.textFields["sync.word.\($0)"].firstMatch.value as? String ?? "" }
        XCTAssertEqual(typed, ["acid", "bacon", "cider", "quiet", "lunar", "seven"])

        // A word that is not on the list is marked once the field is left.
        let sixth = app.textFields["sync.word.6"].firstMatch
        // A short word sits at the start, so a tap in the middle lands after it.
        let clear = String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8)
        sixth.tap()
        sixth.typeText(clear + "sevenx")
        let server = app.textFields["sync.joinServer"].firstMatch
        server.tap()
        server.typeText("sync.example.org")
        XCTAssertEqual(sixth.value as? String, "Not one of the words")
        XCTAssertFalse(pair.isEnabled, "Pair with a word that is not on the list")

        sixth.tap()
        sixth.typeText(clear + "seven")
        server.tap()
        XCTAssertTrue(pair.isEnabled, "Pair stays off with six words and an address")
    }

    /// Flow 7, sync off (`sync-off-dim`): Inkstead Sync says why it can't be
    /// picked, each way says what it covers, and the ways in for a device
    /// that joins say when to use them.
    @MainActor
    func testSyncOffSaysWhyAndWhenForEachWay() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the settings sheet is checked on iPad")
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()

        let settings = app.buttons["settings.open"].firstMatch
        // On the sidebar's card, which an iPad in portrait keeps hidden until shown (K6 iPad: "app did not start").
        if !settings.waitForExistence(timeout: 15) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "app did not start")
        settings.tap()
        let syncGroup = app.buttons["settings.group.sync"].firstMatch
        XCTAssertTrue(syncGroup.waitForExistence(timeout: 5))
        syncGroup.tap()

        let inkstead = app.descendants(matching: .any)["sync.choose.inkstead"].firstMatch
        XCTAssertTrue(inkstead.waitForExistence(timeout: 5), "Choose how to sync missing: is sync off?")
        XCTAssertTrue(inkstead.label.contains("Not available yet: the hosted service isn't running."), inkstead.label)
        XCTAssertTrue(app.descendants(matching: .any)["sync.choose.server"].firstMatch.label.contains("inkstead-sync, WebDAV or Nextcloud"))
        let join = app.buttons["sync.join"].firstMatch
        XCTAssertTrue(join.label.contains("Scan the code that Add a device shows there, or type six words"), join.label)
        XCTAssertTrue(app.buttons["sync.recover"].firstMatch.label.contains("When you no longer have your other devices"))

        // Your own server offers WebDAV or Nextcloud on its page.
        app.buttons["sync.choose.server"].firstMatch.tap()
        XCTAssertTrue(app.buttons["sync.server.webdav"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Your own server"].firstMatch.exists)
    }
}
