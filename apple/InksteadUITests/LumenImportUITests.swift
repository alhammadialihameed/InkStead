// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Import with its Lumen look (`-lumen.importer`, Debug builds): a card for each app Import has, with the same
/// identifiers, and a card still opens that app's page.
final class LumenImportUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testReopenEarlierImportReport() throws {
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh() + ["-lumen.importer", "-onenote.stub"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        if !app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 10) {
            LibraryTestSteps.showSidebar(app)
        }
        LibraryTestSteps.openImport(app)
        let oneNote = app.buttons["import.app.onenote"].firstMatch
        XCTAssertTrue(oneNote.waitForExistence(timeout: 5))
        oneNote.tap()
        let signIn = app.buttons["import.onenote.signIn"].firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 5))
        signIn.tap()
        let home = app.buttons["import.onenote.notebook.nb-home"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 10))
        home.tap()
        let start = app.buttons["import.start"].firstMatch
        for _ in 0..<4 where !start.isHittable { app.swipeUp() }
        start.tap()
        let title = app.staticTexts["report.title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        let headline = title.label
        app.buttons["report.close"].firstMatch.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        LibraryTestSteps.openImport(app)
        XCTAssertTrue(oneNote.waitForExistence(timeout: 5))
        let report = app.buttons["import.history.report"].firstMatch
        for _ in 0..<5 where !report.isHittable { app.swipeUp() }
        XCTAssertTrue(report.isHittable)
        report.tap()
        let text = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", headline)).firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "earlier-import"
        shot.lifetime = .keepAlways
        add(shot)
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
        XCTAssertTrue(onenote.waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "import-sources"
        shot.lifetime = .keepAlways
        add(shot)
        for id in ["appleNotes", "onenote", "notebooks", "obsidian", "evernote"] {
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
