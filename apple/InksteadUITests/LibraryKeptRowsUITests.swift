// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 1's kept rows (owner-kept-rows.md) on an iPad and an iPhone: Recent's Clear Recent, an empty folder's Move
/// here, and "I only have PDFs" in an app's import steps.
final class LibraryKeptRowsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    private func launch() -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed"] + UITestLaunch.fresh(language: "en")
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")
        return app
    }

    /// A notebook opened shows in Recent; Clear Recent (after its question) empties the list.
    @MainActor
    func testClearRecentEmptiesTheList() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Recent is a sidebar place on the iPad")
        let app = launch()
        PhoneLibrary.openNotebook(app)
        app.buttons["editor.back"].firstMatch.tap()
        LibraryTestSteps.showSidebar(app)
        let recent = SidebarList.row(app, "sidebar.recent")
        XCTAssertTrue(recent.waitForExistence(timeout: 5), "Recent not in the sidebar")
        recent.tap()
        let clear = app.buttons["recent.clear"].firstMatch
        XCTAssertTrue(clear.waitForExistence(timeout: 5), "no Clear Recent")
        XCTAssertTrue(clear.isEnabled, "Clear Recent is off with a notebook in Recent")
        clear.tap()
        // The question's own Clear Recent: the alert's button, not the bar's.
        let confirm = app.alerts.buttons["Clear Recent"].firstMatch
        let sheetConfirm = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "Clear Recent", "recent.clear")).firstMatch
        if confirm.waitForExistence(timeout: 3) { confirm.tap() } else { sheetConfirm.tap() }
        XCTAssertTrue(app.staticTexts["Notes you open show up here."].firstMatch.waitForExistence(timeout: 5),
                      "Recent is not empty after Clear Recent")
    }

    /// A new, empty folder: Move here lists the library; one item picked and moved shows in the folder.
    @MainActor
    func testMoveHereBringsAnItemIntoAnEmptyFolder() {
        let app = launch()
        LibraryTestSteps.showAllNotes(app)
        LibraryTestSteps.newItem(app, "new.folder").tap()
        let field = app.textFields["newFolder.name"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "New folder sheet not shown")
        field.tap()
        field.typeText("Kept rows")
        app.buttons["newFolder.create"].firstMatch.tap()

        let moveHere = app.buttons["empty.moveHere"].firstMatch
        XCTAssertTrue(moveHere.waitForExistence(timeout: 10), "no Move here in the empty folder")
        XCTAssertTrue(app.buttons["empty.new"].firstMatch.exists, "no New in this folder")
        XCTAssertTrue(app.buttons["empty.import"].firstMatch.exists, "no Import")
        moveHere.tap()
        let item = app.buttons["moveHere.item"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10), "Move here lists nothing from the sample library")
        let move = app.buttons["moveHere.move"].firstMatch
        XCTAssertFalse(move.isEnabled, "Move is on before anything is picked")
        item.tap()
        XCTAssertTrue(move.isEnabled, "Move stays off with an item picked")
        move.tap()
        XCTAssertFalse(moveHere.waitForExistence(timeout: 5), "the folder is still empty after Move")
    }

    /// Goodnotes' import steps: I only have PDFs leads to the PDF and files import (Other files).
    @MainActor
    func testIOnlyHavePDFsGoesToThePDFImport() {
        let app = launch()
        LibraryTestSteps.openImport(app)
        let goodnotes = app.buttons["import.app.goodnotes"].firstMatch
        XCTAssertTrue(goodnotes.waitForExistence(timeout: 5), "no Goodnotes in the import sheet")
        goodnotes.tap()
        let onlyPDFs = app.buttons["import.onlyPDFs"].firstMatch
        XCTAssertTrue(onlyPDFs.waitForExistence(timeout: 5), "no I only have PDFs in Goodnotes' steps")
        onlyPDFs.tap()
        XCTAssertTrue(app.staticTexts["Other files"].firstMatch.waitForExistence(timeout: 5), "not on the PDF and files import")
        XCTAssertFalse(app.buttons["import.onlyPDFs"].firstMatch.exists, "Other files offers I only have PDFs")
    }
}
