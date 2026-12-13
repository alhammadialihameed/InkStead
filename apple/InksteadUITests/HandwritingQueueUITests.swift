// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Flow 5: handwriting in a notebook that was never opened is found from
/// search, because the background queue reads it after launch.
final class HandwritingQueueUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testHandwritingIsFoundWithoutOpeningTheNotebook() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        // "Field notes", two handwritten pages, never opened.
        app.launchArguments += ["-demo.handwriting"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")

        // Search is a sidebar place on an iPad and a row on the Notes home on an iPhone (train 6 part 6: the phone has
        // no sidebar.search).
        if PhoneLibrary.usesTabletShell(app) {
            app.buttons["sidebar.search"].firstMatch.tap()
        } else {
            PhoneLibrary.showNotes(app)
            let row = app.buttons["notes.search"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5), "no Search on the Notes home")
            row.tap()
        }
        let field = app.searchFields["search.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "search field not found")
        field.tap()
        field.typeText("Forest")

        // The hit fills in once the queue has read the page.
        let hit = app.buttons["search.hit.handwriting"].firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: 120), "handwriting not found from search")
        XCTAssertTrue(app.staticTexts["Field notes"].firstMatch.exists || app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "Field notes")).firstMatch.exists, "hit is not in Field notes")

        // Nothing is left to read: the note about pages being recognized goes.
        let pending = app.staticTexts["search.pending"].firstMatch
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: pending)
        wait(for: [gone], timeout: 120)
    }
}
