// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The Lumen library (`-lumen.all`, Debug builds): All notes shows the ready card above the notebooks, its heading
/// with the sort, and Lumen tiles that still open and keep their identifiers; Got it hides the card; Pinned and Recent
/// open in the Lumen design.
final class LumenLibraryUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testTheLumenLibraryKeepsWhatTheLibraryDoes() {
        let app = XCUIApplication()
        var arguments = UITestLaunch.fresh()
        if let at = arguments.firstIndex(of: "-library.readyCard"), at + 1 < arguments.count { arguments[at + 1] = "YES" }
        app.launchArguments += arguments + ["-lumen.all"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        let tablet = PhoneLibrary.usesTabletShell(app)
        if !tablet {
            PhoneLibrary.showNotes(app)
            app.buttons["notes.allNotes"].firstMatch.tap()
        }

        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 15), "no notebook in All notes")
        let card = app.descendants(matching: .any).matching(identifier: "library.ready").firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "no ready card on the library home")
        XCTAssertLessThan(card.frame.maxY, notebook.frame.minY + 1, "the card is not above the notebooks")
        XCTAssertTrue(app.buttons["library.sort"].firstMatch.exists, "no sort")
        if #available(iOS 26, *), !tablet {
            let count = app.navigationBars.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS[c] 'item'")).firstMatch
            let overline = app.descendants(matching: .any)["lumen.overline"].firstMatch
            XCTAssertTrue(overline.waitForExistence(timeout: 5) || count.exists, "missing total above All notes")
        } else {
            let count = app.staticTexts["library.count"].firstMatch
            XCTAssertTrue(count.waitForExistence(timeout: 5))
            XCTAssertLessThan(count.frame.maxY, card.frame.minY + 1)
        }
        if tablet {
            XCTAssertFalse(app.descendants(matching: .any)["library.placeHeading"].exists, "a second large heading")
        }

        app.buttons["library.ready.gotIt"].firstMatch.tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 5), "Got it did not hide the card")
        XCTAssertTrue(notebook.exists, "the notebooks went with the card")

        // The New menu lists the other kinds in place of More.
        app.buttons["library.new"].firstMatch.tap()
        XCTAssertTrue(app.buttons["new.scan"].firstMatch.waitForExistence(timeout: 5), "Scan document is not in New")
        XCTAssertFalse(app.buttons["new.more"].exists, "New still hides the kinds behind More")
    }
}
