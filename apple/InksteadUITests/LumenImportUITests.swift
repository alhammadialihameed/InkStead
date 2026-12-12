// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Import with its Lumen look (`-lumen.importer`, Debug builds): a card for each app Import has, with the same
/// identifiers, and a card still opens that app's page.
final class LumenImportUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTheSourceCardsAreTheAppsImportHas() throws {
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh() + ["-lumen.importer"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        // Settings is in the sidebar on an iPad, which portrait keeps hidden until shown.
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 15) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "app did not start")

        LibraryTestSteps.openImport(app)
        // The cards are a lazy grid: the later groups are made once scrolled to.
        let onenote = app.buttons["import.app.onenote"].firstMatch
        for id in ["goodnotes", "notability", "onenote", "obsidian", "evernote"] {
            let card = app.buttons["import.app.\(id)"].firstMatch
            for _ in 0..<4 where !card.waitForExistence(timeout: 2) {
                // In the sheet's margin beside the cards, never on a card (a drag that starts on one can open it).
                // The sheet's own scroll view comes after the library's behind it.
                let page = app.scrollViews.allElementsBoundByIndex.last ?? app.scrollViews.firstMatch
                let start = page.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 8, dy: page.frame.height * 0.8))
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -page.frame.height * 0.5)))
            }
            XCTAssertTrue(card.exists, "no \(id) card")
        }
        // Back to the top: until the card sits well inside the page, below its solid header (a hit test there throws).
        for _ in 0..<4 {
            let page = app.scrollViews.allElementsBoundByIndex.last ?? app.scrollViews.firstMatch
            if onenote.exists, onenote.frame.minY > page.frame.minY + 80, onenote.frame.maxY < page.frame.maxY { break }
            let start = page.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 8, dy: page.frame.height * 0.3))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: page.frame.height * 0.5)))
        }
        onenote.tap()
        XCTAssertTrue(app.buttons["import.onenote.signIn"].firstMatch.waitForExistence(timeout: 5), "the OneNote page did not open")
    }
}
