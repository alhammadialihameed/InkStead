// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Folder colors, covers and pins (M9) on the sample library: a color and a
/// symbol for a folder, a built-in cover for a notebook, and a pinned note
/// and folder that show under Pinned, and the pinned note leading All notes.
final class LooksUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    private func tile(_ app: XCUIApplication, _ kind: String, startingWith name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "library.\(kind)", name)).firstMatch
    }

    private func menu(_ app: XCUIApplication, on element: XCUIElement, choose id: String) {
        // All notes lists every note now (decision 4): a tile further down is made once scrolled to.
        for _ in 0..<6 where !(element.waitForExistence(timeout: 3) && element.isHittable) {
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element) not found")
        element.press(forDuration: 1.2)
        let item = app.buttons[id].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "\(id) not in the menu")
        item.tap()
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    func testRecentNotebookOpensAndSharesGridActions() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "This route opens All notes in the tablet sidebar.")
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = UITestLaunch.fresh() + ["-lumen.all", "-demo.liveMath"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        let canvas = PhoneLibrary.openNotebook(app, titled: "Live math")
        app.buttons["editor.back"].firstMatch.tap()
        let recent = app.buttons["library.recentItem"].firstMatch
        XCTAssertTrue(recent.waitForExistence(timeout: 10))
        recent.tap()
        XCTAssertTrue(canvas.waitForExistence(timeout: 10))
        app.buttons["editor.back"].firstMatch.tap()
        menu(app, on: recent, choose: "item.rename")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(recent.label.contains("Live math"))
        menu(app, on: recent, choose: "item.cover")
        let waves = app.buttons["cover.teal-waves"].firstMatch
        XCTAssertTrue(waves.waitForExistence(timeout: 5))
        waves.tap()
        app.buttons["cover.done"].firstMatch.tap()
        menu(app, on: recent, choose: "item.rename")
        let field = app.textFields["rename.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12) + "Geometry")
        app.buttons["Rename"].firstMatch.tap()
        let renamed = tile(app, "notebook", startingWith: "Geometry")
        XCTAssertTrue(renamed.waitForExistence(timeout: 10))
        XCTAssertTrue(recent.label.contains("Geometry"))
        recent.tap()
        XCTAssertTrue(canvas.waitForExistence(timeout: 10))
        app.buttons["editor.back"].firstMatch.tap()
        menu(app, on: renamed, choose: "item.cover")
        XCTAssertTrue(waves.waitForExistence(timeout: 5))
        XCTAssertTrue(waves.isSelected)
    }

    @MainActor
    func testFolderLookCoverAndPins() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo.seed"]
        // UI-15: past the first run, in a new library.
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let phone = !PhoneLibrary.usesTabletShell(app)

        // A color and a symbol for School: a top-level folder, in the iPad sidebar or on the iPhone's Notes home
        // (All notes lists notes only, decision 4).
        menu(app, on: LibraryTestSteps.folder(app, startingWith: "School"), choose: "item.folderLook")
        let teal = app.buttons["look.color.teal"].firstMatch
        XCTAssertTrue(teal.waitForExistence(timeout: 5))
        teal.tap()
        XCTAssertTrue(teal.wait(for: \.isSelected, toEqual: true, timeout: 5), "the color was not applied")
        let science = app.buttons["look.symbol.science"].firstMatch
        if !science.waitForExistence(timeout: 2) { app.swipeUp() }
        XCTAssertTrue(science.waitForExistence(timeout: 5))
        science.tap()
        attach(app, "folder-look-sheet")
        app.buttons["look.done"].firstMatch.tap()

        // Pin a folder.
        menu(app, on: LibraryTestSteps.folder(app, startingWith: "Work"), choose: "item.pin")

        // A built-in cover for the notebook, and a pin, in All notes.
        LibraryTestSteps.showAllNotes(app)
        menu(app, on: tile(app, "notebook", startingWith: "Sketchbook"), choose: "item.cover")
        let waves = app.buttons["cover.teal-waves"].firstMatch
        XCTAssertTrue(waves.waitForExistence(timeout: 10))
        waves.tap()
        attach(app, "cover-sheet")
        app.buttons["cover.done"].firstMatch.tap()
        menu(app, on: tile(app, "notebook", startingWith: "Sketchbook"), choose: "item.pin")
        // Decision 5: the pinned notebook leads All notes' one grid; there is no separate Pinned section.
        // (Its label starts with its badge, "Pinned, Sketchbook…", so the name is looked for anywhere in it.)
        // Back to the top first: the grid is lazy, so after the scroll to Sketchbook the first tile in the tree is one
        // near there, not the first of All notes (batch 3d).
        for _ in 0..<6 { app.swipeDown(velocity: .fast) }
        let first = app.buttons.matching(NSPredicate(format: "identifier IN %@", ["library.notebook", "library.note", "library.file"])).firstMatch
        let leads = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in first.exists && first.label.contains("Sketchbook") }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [leads], timeout: 10), .completed,
                       "the pinned notebook does not lead All notes: \(first.exists ? first.label : "no tile")")
        XCTAssertFalse(app.buttons["pinned.item"].firstMatch.exists, "All notes still has a Pinned section")

        // Pinned lists both: a row on the iPhone's Notes home, a sidebar place on an iPad.
        if phone {
            PhoneLibrary.back(app)
            let pinnedRow = app.buttons["notes.pinned"].firstMatch
            XCTAssertTrue(pinnedRow.waitForExistence(timeout: 10), "Pinned is not on the Notes tab")
            pinnedRow.tap()
        } else {
            app.buttons["sidebar.pinned"].firstMatch.tap()
        }
        let pinned = app.buttons.matching(identifier: "pinned.item")
        XCTAssertTrue(pinned.firstMatch.waitForExistence(timeout: 10), "Pinned is empty")
        XCTAssertEqual(pinned.count, 2)
        attach(app, "home-with-pins")
    }
}
