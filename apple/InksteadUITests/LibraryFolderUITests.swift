// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Folders in flow 1 on an iPad and an iPhone: New folder is one sheet whose Create opens the new, empty folder
/// (decision 19 B), with "New in this folder" and Import; a folder lists its own folders first with a New folder tile;
/// Rename is titled by kind; and a name already used offers "Name (2)" (`name-clash`).
final class LibraryFolderUITests: XCTestCase {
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
        app.launchArguments += UITestLaunch.fresh()
        app.launchArguments += ["-lumen.fresh"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        LibraryTestSteps.showAllNotes(app)
        XCTAssertTrue(app.buttons["library.new"].firstMatch.waitForExistence(timeout: 15), "no New")
        return app
    }

    /// Fills the New folder sheet and creates the folder.
    @MainActor
    private func createFolder(_ app: XCUIApplication, named name: String) {
        let field = app.textFields["newFolder.name"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "New folder is not a sheet with a name")
        field.tap()
        field.typeText(name)
        let create = app.buttons["newFolder.create"].firstMatch
        XCTAssertTrue(create.isEnabled, "Create is dimmed with a name")
        create.tap()
    }

    @MainActor
    private func waitForTitle(_ app: XCUIApplication, _ title: String, _ message: String) {
        let bar = app.navigationBars.matching(NSPredicate(format: "identifier == %@", title)).firstMatch
        let text = app.staticTexts[title].firstMatch
        let found = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in bar.exists || text.exists }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [found], timeout: 10), .completed, message)
    }

    @MainActor
    func testNewFolderOpensItAndATakenNameGetsANumber() {
        let app = launch()
        LibraryTestSteps.newItem(app, "new.folder").tap()
        let place = app.descendants(matching: .any)["newFolder.place"].firstMatch
        XCTAssertTrue(place.waitForExistence(timeout: 5), "the sheet does not say where the folder goes")
        XCTAssertTrue(app.buttons["newFolder.create"].firstMatch.exists)
        XCTAssertFalse(app.buttons["newFolder.create"].firstMatch.isEnabled, "Create is not dimmed without a name")
        createFolder(app, named: "Biology")

        // Create opened the new folder, empty: the line, New in this folder and Import.
        waitForTitle(app, "Biology", "Create did not open the new folder")
        XCTAssertTrue(app.buttons["empty.new"].firstMatch.waitForExistence(timeout: 5), "no New in this folder")
        XCTAssertTrue(app.buttons["empty.import"].firstMatch.exists, "no Import in the empty folder")
        app.buttons["empty.new"].firstMatch.tap()
        XCTAssertTrue(app.buttons["new.notebook"].firstMatch.waitForExistence(timeout: 5), "New in this folder opens no New menu")
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.1)).tap()

        // The same name again, from All notes: the sheet says so, and Create makes "Biology (2)".
        LibraryTestSteps.showAllNotes(app)
        LibraryTestSteps.newItem(app, "new.folder").tap()
        createFolder(app, named: "Biology")
        waitForTitle(app, "Biology (2)", "a taken name did not become Biology (2)")
    }

    @MainActor
    func testAFolderListsItsFoldersFirstAndRenameSaysWhenANameIsTaken() {
        let app = launch()
        LibraryTestSteps.newItem(app, "new.folder").tap()
        createFolder(app, named: "Physics")
        waitForTitle(app, "Physics", "Create did not open the new folder")

        // Two folders inside, from the New folder tile, each opened and left.
        for name in ["Lab", "Notes"] {
            let tile = app.buttons["library.newFolderTile"].firstMatch
            if !tile.waitForExistence(timeout: 3) {
                // An empty folder has no tile yet: New in this folder › Folder.
                app.buttons["empty.new"].firstMatch.tap()
                app.buttons["new.folder"].firstMatch.tap()
            } else {
                tile.tap()
            }
            createFolder(app, named: name)
            waitForTitle(app, name, "Create did not open \(name)")
            LibraryTestSteps.goBack(app)
        }
        let notes = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "library.folder", "Notes")).firstMatch
        XCTAssertTrue(notes.waitForExistence(timeout: 10), "the subfolders are not listed")
        XCTAssertTrue(app.buttons["library.newFolderTile"].firstMatch.exists, "no New folder tile beside the subfolders")

        // Rename Notes to Lab: titled by kind, and the taken name offers Lab (2).
        notes.press(forDuration: 1.2)
        let rename = app.buttons["item.rename"].firstMatch
        XCTAssertTrue(rename.waitForExistence(timeout: 5), "no Rename in the folder's menu")
        rename.tap()
        XCTAssertTrue(app.staticTexts["Rename folder"].firstMatch.waitForExistence(timeout: 5), "Rename is not titled by kind")
        let field = app.textFields["rename.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12) + "Lab")
        app.buttons["Rename"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["“Lab” is already used"].firstMatch.waitForExistence(timeout: 5), "no name-clash dialog")
        let use = app.buttons["Use “Lab (2)”"].firstMatch
        XCTAssertTrue(use.exists, "the dialog offers no Lab (2)")
        XCTAssertTrue(app.buttons["Choose another name"].firstMatch.exists)
        use.tap()
        let renamed = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "library.folder", "Lab (2)")).firstMatch
        XCTAssertTrue(renamed.waitForExistence(timeout: 5), "Notes did not become Lab (2)")
    }
}
