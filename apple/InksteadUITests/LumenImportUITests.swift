// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Import with its Lumen look (`-lumen.importer`, Debug builds): a card for each app Import has, with the same
/// identifiers, and a card still opens that app's page.
final class LumenImportUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testWideImportKeepsSourcesBesideTheDetail() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        defer { XCUIDevice.shared.orientation = .portrait }
        let env = ProcessInfo.processInfo.environment
        let theme = env["SCREENSHOT_THEME"] ?? "light"
        let language = env["SCREENSHOT_LANGUAGE"] ?? "en"
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = UITestLaunch.fresh(language: language) + ["-lumen.importer", "-ui.theme", theme]
        UITestLaunch.silenceLogs(app)
        app.launch()
        if !app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 10) {
            LibraryTestSteps.showSidebar(app)
        }
        // A windowed iPad can stay in portrait after a device turn. Make room
        // for the two import columns if the library sidebar still takes a third.
        let settings = app.buttons["settings.open"].firstMatch
        XCTAssertTrue(settings.isHittable)
        let narrow = app.windows.firstMatch.frame.width < 960
        if narrow {
            app.buttons["Hide Sidebar"].firstMatch.tap()
            XCTAssertTrue(settings.waitForNonExistence(timeout: 5))
        }
        LibraryTestSteps.openImport(app)
        let source = app.buttons["import.app.onenote"].firstMatch
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["import.choose"].firstMatch.exists)
        source.tap()
        let signIn = app.buttons["import.onenote.signIn"].firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 5))
        XCTAssertTrue(source.isSelected)
        XCTAssertFalse(app.sheets.firstMatch.exists)
        if !narrow { XCTAssertTrue(settings.isHittable) }
        XCTAssertTrue(source.frame.maxX <= signIn.frame.minX || signIn.frame.maxX <= source.frame.minX)
        if let dir = env["SCREENSHOT_DIR"], !dir.isEmpty {
            let file = URL(fileURLWithPath: dir).appendingPathComponent("ipad-\(theme)-\(language)-import-columns.png")
            try app.screenshot().pngRepresentation.write(to: file)
        }
        app.buttons["import.app.appleNotes"].firstMatch.tap()
        XCTAssertTrue(app.buttons["import.choose"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(signIn.exists)
        if narrow {
            LibraryTestSteps.showSidebar(app)
            XCTAssertTrue(settings.isHittable)
            // The compact detail keeps Apple Notes on top of its source list.
            XCTAssertTrue(app.buttons["import.choose"].firstMatch.isHittable)
            XCTAssertFalse(signIn.exists)
            app.buttons["Hide Sidebar"].firstMatch.tap()
            XCTAssertTrue(source.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["import.app.appleNotes"].firstMatch.isSelected)
        }
        let back = app.buttons["import.sources.back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        XCTAssertTrue(app.buttons["import.choose"].firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        XCTAssertFalse(source.isSelected)
    }

    @MainActor
    func testPDFNotebookAndUndo() throws {
        let env = ProcessInfo.processInfo.environment
        let theme = env["SCREENSHOT_THEME"] ?? "light"
        let language = env["SCREENSHOT_LANGUAGE"] ?? "en"
        let app = LumenExtras.launch(language: language, theme: theme, extra: ["-lumen.importer", "-import.localPDF"])
        if !app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 10) {
            LibraryTestSteps.showSidebar(app)
        }
        func capture(_ name: String) throws {
            guard let dir = env["SCREENSHOT_DIR"], !dir.isEmpty else { return }
            let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
            let file = URL(fileURLWithPath: dir).appendingPathComponent("\(device)-\(theme)-\(language)-\(name).png")
            try app.screenshot().pngRepresentation.write(to: file)
        }
        func tap(_ id: String) {
            let item = app.buttons[id].firstMatch
            for _ in 0..<7 where !item.isHittable { app.swipeUp() }
            XCTAssertTrue(item.waitForExistence(timeout: 5), id)
            item.tap()
        }
        LibraryTestSteps.openImport(app)
        XCTAssertTrue(app.buttons["import.app.appleNotes"].firstMatch.waitForExistence(timeout: 5))
        try capture("sources")
        tap("import.app.appleNotes")
        tap("import.choose")
        tap("import.start")
        XCTAssertTrue(app.staticTexts["import.pdf.explanation"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["import.pdf.original"].firstMatch.exists)
        XCTAssertFalse(app.buttons["import.pdf.ink"].firstMatch.exists)
        try capture("pdf-choice")
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCUIDevice.shared.orientation = .landscapeLeft
            XCTAssertTrue(app.buttons["import.pdf.notebook"].firstMatch.waitForExistence(timeout: 5))
        }
        defer { XCUIDevice.shared.orientation = .portrait }
        tap("import.pdf.notebook")
        let title = app.staticTexts["report.title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        try capture("pdf-report")
        tap("report.close")
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        LibraryTestSteps.openImport(app)
        XCTAssertTrue(app.buttons["import.app.appleNotes"].firstMatch.waitForExistence(timeout: 5))
        tap("import.history.report")
        XCTAssertTrue(app.buttons["import.history.preview"].firstMatch.waitForExistence(timeout: 10))
        tap("import.history.preview")
        XCTAssertTrue(app.buttons["import.history.confirm"].firstMatch.waitForExistence(timeout: 10))
        tap("import.history.confirm")
        XCTAssertTrue(app.descendants(matching: .any)["import.history.result"].firstMatch.waitForExistence(timeout: 15))
    }

    @MainActor
    func testLockDismissesPendingPDFChoice() throws {
        let app = XCUIApplication()
        app.launchArguments = UITestLaunch.fresh(keepCrashes: true) + [
            "-lumen.importer", "-import.localPDF",
            "-privacy.appLock", #""{\"after\":0,\"on\":true,\"quickCapture\":false}""#,
            "-applock.fakeAuth", "YES", "-applock.skipAutomaticPrompt"
        ]
        UITestLaunch.silenceLogs(app)
        app.launch()
        let unlock = app.buttons["applock.unlock"].firstMatch
        func enter() {
            XCTAssertTrue(unlock.waitForExistence(timeout: 15))
            XCTAssertTrue(unlock.wait(for: \.isHittable, toEqual: true, timeout: 10))
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
            unlock.tap()
            // The launch cover can still be settling when XCTest first reports
            // the button as hittable. Retry only on the same visible lock screen.
            if !unlock.waitForNonExistence(timeout: 3), unlock.isHittable,
               app.otherElements["applock.screen"].firstMatch.exists {
                unlock.tap()
            }
            XCTAssertTrue(unlock.waitForNonExistence(timeout: 7))
        }
        enter()
        LibraryTestSteps.openImport(app)
        for id in ["import.app.appleNotes", "import.choose", "import.start"] {
            let item = app.buttons[id].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 10), id)
            item.tap()
        }
        let choice = app.buttons["import.pdf.notebook"].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 10))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) ||
                      app.wait(for: .runningBackgroundSuspended, timeout: 5))
        app.activate()
        XCTAssertTrue(unlock.waitForExistence(timeout: 15))
        XCTAssertFalse(choice.exists)
        enter()
        XCTAssertFalse(choice.waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["report.title"].firstMatch.exists)
    }

    @MainActor
    func testReopenEarlierImportReport() throws {
        let env = ProcessInfo.processInfo.environment
        let theme = env["SCREENSHOT_THEME"] ?? "light"
        let language = env["SCREENSHOT_LANGUAGE"] ?? "en"
        let app = LumenExtras.launch(language: language, theme: theme, extra: ["-lumen.importer", "-import.localDocument"])
        func capture(_ name: String) throws {
            guard let dir = env["SCREENSHOT_DIR"], !dir.isEmpty else { return }
            let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
            let file = URL(fileURLWithPath: dir).appendingPathComponent("\(device)-\(theme)-\(language)-\(name).png")
            try app.screenshot().pngRepresentation.write(to: file)
        }
        func reveal(_ id: String) -> XCUIElement {
            let button = app.buttons[id].firstMatch
            for _ in 0..<7 where !button.isHittable { app.swipeUp() }
            XCTAssertTrue(button.isHittable, id)
            return button
        }
        if !app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 10) {
            LibraryTestSteps.showSidebar(app)
        }
        LibraryTestSteps.openImport(app)
        let source = app.buttons["import.app.appleNotes"].firstMatch
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        source.tap()
        reveal("import.choose").tap()
        reveal("import.start").tap()
        let title = app.staticTexts["report.title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        app.buttons["report.close"].firstMatch.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        LibraryTestSteps.openImport(app)
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        let report = reveal("import.history.report")
        try capture("history")
        report.tap()
        XCTAssertTrue(app.buttons["import.history.preview"].firstMatch.waitForExistence(timeout: 10))
        try capture("earlier-import")
        reveal("import.history.preview").tap()
        XCTAssertTrue(app.buttons["import.history.confirm"].firstMatch.waitForExistence(timeout: 10))
        try capture("undo-preview")
        reveal("import.history.confirm").tap()
        XCTAssertTrue(app.buttons["import.history.confirm"].firstMatch.waitForNonExistence(timeout: 15))
        XCTAssertTrue(app.descendants(matching: .any)["import.history.result"].firstMatch.waitForExistence(timeout: 10))
        try capture("undo-result")
        app.buttons["import.history.done"].firstMatch.tap()
        XCTAssertTrue(report.waitForExistence(timeout: 5))
        report.tap()
        XCTAssertTrue(app.descendants(matching: .any)["import.history.heading"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["import.history.preview"].firstMatch.exists)
        try capture("earlier-undo")
        app.buttons["import.history.done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["import.close"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["import.close"].firstMatch.tap()
        LumenExtras.openTrash(app)
        let journal = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Field journal")).firstMatch
        XCTAssertTrue(app.descendants(matching: .any)["trash.item"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(journal.waitForExistence(timeout: 5))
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
