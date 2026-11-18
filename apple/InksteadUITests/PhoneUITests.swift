// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Phone layouts (M9) on the sample library, on an iPhone: the Notes tab lists
/// Pinned and the folders with their menu, and the notebook editor keeps the
/// pen button with this device's tools and More tools, the bookmark in More.
final class PhoneUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "the phone layout is checked on an iPhone")
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    func testNotesTabPinsAFolderAndTheEditorFits() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo.seed"]
        // UI-15: past the first run, in a new library.
        app.launchArguments += UITestLaunch.fresh()
        app.launch()

        // Tabs from an earlier run come back over the library.
        let library = app.buttons["workspace.library"]
        if library.waitForExistence(timeout: 3) { library.tap() }
        app.tabBars.buttons["Notes"].tap()
        XCTAssertTrue(app.buttons["notes.pinned"].waitForExistence(timeout: 10), "Pinned is not on the Notes tab")

        // Pin a folder from its row's menu; the row shows the pin and Pinned lists it.
        let folder = app.buttons.matching(identifier: "notes.folder").firstMatch
        XCTAssertTrue(folder.waitForExistence(timeout: 10), "no folder rows")
        // The library stays between runs, so the folder may be pinned already.
        if !folder.label.contains("Pinned") {
            folder.press(forDuration: 1.2)
            let pin = app.buttons["item.pin"].firstMatch
            XCTAssertTrue(pin.waitForExistence(timeout: 5), "Pin is not in the folder's menu")
            pin.tap()
        }
        let pinnedRow = app.buttons.matching(NSPredicate(format: "identifier == 'notes.folder' AND label CONTAINS 'Pinned'")).firstMatch
        XCTAssertTrue(pinnedRow.waitForExistence(timeout: 5), "the row shows no pin")
        attach(app, "notes-home")
        app.buttons["notes.pinned"].tap()
        XCTAssertTrue(app.buttons["pinned.item"].firstMatch.waitForExistence(timeout: 10), "Pinned is empty")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // A notebook: the pen button fans out the toolbar with More tools last.
        app.buttons["notes.allNotes"].tap()
        let notebook = app.buttons.matching(identifier: "library.notebook").firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10))
        notebook.tap()
        let fan = app.buttons["tool.fan"]
        XCTAssertTrue(fan.waitForExistence(timeout: 10), "no pen button")
        XCTAssertFalse(app.buttons["toolTray"].exists, "a docked tray on a phone")
        XCTAssertFalse(app.buttons["editor.bookmark"].exists, "the bookmark is still in the title bar")
        fan.tap()
        XCTAssertTrue(app.buttons["tool.ballpoint"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tool.more"].exists, "More tools is missing")
        attach(app, "notebook-fan")
        fan.tap()

        app.buttons["editor.more"].tap()
        XCTAssertTrue(app.buttons["editor.bookmark"].waitForExistence(timeout: 5), "the bookmark is not in More")
        // More is a sheet of cards (#174, e2-phone-more): 44 pt rows, Delete page last, Done closes it.
        for id in ["editor.find", "editor.bookmark", "editor.addPage", "editor.overview", "editor.changePaper", "editor.more.info"] {
            let row = app.buttons[id].firstMatch
            XCTAssertTrue(row.exists, "\(id) is not in More")
            // 0.01 pt for the screen's rounding (43.99999999999997 on iOS 26).
            XCTAssertGreaterThanOrEqual(row.frame.height, 44 - 0.01, "\(id) is \(row.frame.height) pt high")
        }
        XCTAssertFalse(app.buttons["editor.focus"].exists, "Focus mode needs the iPad")
        let delete = app.buttons["editor.deletePage"].firstMatch
        XCTAssertTrue(delete.exists, "no Delete page")
        XCTAssertGreaterThan(delete.frame.minY, app.buttons["editor.more.info"].firstMatch.frame.minY, "Delete page is not last")
        app.buttons["editor.more.done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["editor.more"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["editor.more.done"].waitForExistence(timeout: 2), "Done did not close More")
    }
}
