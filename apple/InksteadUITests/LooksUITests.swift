// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Folder colors, covers and pins (M9) on the sample library: a color and a
/// symbol for a folder, a built-in cover for a notebook, and a pinned note
/// and folder that show under Pinned on the library home.
final class LooksUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func tile(_ app: XCUIApplication, _ kind: String, startingWith name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "library.\(kind)", name)).firstMatch
    }

    private func menu(_ app: XCUIApplication, on element: XCUIElement, choose id: String) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(element) not found")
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
    func testFolderLookCoverAndPins() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo.seed"]
        // UI-15: past the first run, in a new library.
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        // On a phone the app opens on the Notes tab's home: the folders and notebooks are under All notes.
        let phone = UIDevice.current.userInterfaceIdiom == .phone
        if phone {
            PhoneLibrary.showNotes(app)
            let allNotes = app.buttons["notes.allNotes"].firstMatch
            let anyFolder = app.buttons.matching(identifier: "library.folder").firstMatch
            for _ in 0..<3 where !anyFolder.exists {
                if allNotes.waitForExistence(timeout: 5), allNotes.isHittable { allNotes.tap() }
                _ = anyFolder.waitForExistence(timeout: 10)
            }
        }

        // A color and a symbol for School.
        menu(app, on: tile(app, "folder", startingWith: "School"), choose: "item.folderLook")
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

        // A built-in cover for the notebook.
        menu(app, on: tile(app, "notebook", startingWith: "Sketchbook"), choose: "item.cover")
        let waves = app.buttons["cover.teal-waves"].firstMatch
        XCTAssertTrue(waves.waitForExistence(timeout: 10))
        waves.tap()
        attach(app, "cover-sheet")
        app.buttons["cover.done"].firstMatch.tap()

        // Pin a folder and a note.
        menu(app, on: tile(app, "folder", startingWith: "Work"), choose: "item.pin")
        menu(app, on: tile(app, "notebook", startingWith: "Sketchbook"), choose: "item.pin")

        // On a phone Pinned is a row on the Notes home: back from All notes, then Pinned.
        if phone {
            app.navigationBars.buttons.element(boundBy: 0).tap()
            let pinnedRow = app.buttons["notes.pinned"].firstMatch
            XCTAssertTrue(pinnedRow.waitForExistence(timeout: 10), "Pinned is not on the Notes tab")
            pinnedRow.tap()
        }
        let pinned = app.buttons.matching(identifier: "pinned.item")
        XCTAssertTrue(pinned.firstMatch.waitForExistence(timeout: 10), "Pinned is not on the home")
        XCTAssertEqual(pinned.count, 2)
        attach(app, "home-with-pins")
    }
}
