// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The Lumen Search place (`-lumen.search`, Debug builds) on the demo library: words typed find real results with their
/// count, a word that is nowhere shows the no-results state with Search all libraries, and a search made comes back as a
/// recent search. The `Shots` tests take the review screenshots with the Lumen shell on (iPad sidebar, iPhone Notes
/// stack) in light, dark and Arabic; with `LUMEN_SHOTS_DIR` set (`TEST_RUNNER_LUMEN_SHOTS_DIR`) they also write them there.
final class LumenSearchUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTheLumenPlaceFindsShowsNothingFoundAndRemembers() throws {
        let app = launch(["-lumen.search"])
        openSearch(app, lumenShell: false)
        XCTAssertTrue(lumenPage(app).waitForExistence(timeout: 10), "the Lumen place did not show")
        XCTAssertTrue(app.descendants(matching: .any)["search.kind.notebook"].firstMatch.exists, "the kind chips")

        search(app, "pendulum", submit: true)
        let result = app.buttons["search.result"].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 20), "the demo library's pendulum note was not found")
        XCTAssertTrue(result.label.contains("pendulum") || result.label.contains("Pendulum"), result.label)
        XCTAssertTrue(app.staticTexts["search.count"].firstMatch.exists, "the result count")
        XCTAssertTrue(app.descendants(matching: .any)["search.source.typed"].firstMatch.exists, "the source tabs")

        search(app, "zqxjv")
        XCTAssertTrue(app.descendants(matching: .any)["search.empty"].firstMatch.waitForExistence(timeout: 15),
                      "the no-results state")
        XCTAssertTrue(app.buttons["search.tryAllLibraries"].firstMatch.exists, "Search all libraries")

        search(app, "")
        XCTAssertTrue(app.buttons["search.recent"].firstMatch.waitForExistence(timeout: 5), "the recent search")
    }

    @MainActor
    func testSearchHasItsOwnTabWithoutExtraPlaces() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "Only the compact shell has tabs")
        let app = launch(["-lumen.shell", "-lumen.search"])
        // iOS 26 can draw the search-role tab without its identifier, as a plain "Search" button.
        let search = app.buttons.matching(NSPredicate(
            format: "identifier == 'lumen.tab.search' OR (identifier == '' AND label == 'Search')")).firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "no Search tab")
        search.tap()
        XCTAssertTrue(app.searchFields["search.field"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(search.isSelected)
    }

    @MainActor
    func testShotsLight() throws { try shots(name: "light", ["-ui.theme", "light"]) }

    @MainActor
    func testShotsDark() throws { try shots(name: "dark", ["-ui.theme", "dark"]) }

    @MainActor
    func testShotsArabic() throws {
        // The Arabic start pushes its language into the library's synced settings, and the next start without launch
        // arguments (the unit tests' host app) would pull it back and stay in Arabic. Leave a library in English.
        addTeardownBlock { @MainActor in
            let app = XCUIApplication()
            app.launchArguments += UITestLaunch.fresh(language: "en")
            UITestLaunch.silenceLogs(app)
            app.launch()
            // Settings lives in the collapsible sidebar. New stays in the library toolbar.
            let ready = PhoneLibrary.usesTabletShell(app) ? "library.new" : "settings.open"
            XCTAssertTrue(app.buttons[ready].firstMatch.waitForExistence(timeout: 20), "the English start did not finish")
            app.terminate()
        }
        try shots(name: "arabic", ["-ui.theme", "light"], language: "ar")
    }

    // MARK: Steps

    @MainActor
    private func shots(name: String, _ arguments: [String], language: String = "en") throws {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        // The default handler follows the privacy link and leaves the search field unfocused.
        addUIInterruptionMonitor(withDescription: "Decline the keyboard's dictation prompt") { alert in
            guard alert.label == "Enable Dictation?" else { return false }
            let cancel = alert.buttons.matching(NSPredicate(format: "label IN %@", ["Not Now", "Cancel", "Don't Enable", "Don’t Enable"])).firstMatch
            guard cancel.exists else { return false }
            cancel.tap()
            return true
        }
        let app = launch(["-lumen.all", "-lumen.extraPlaces"] + arguments, language: language)
        openSearch(app, lumenShell: true)
        XCTAssertTrue(lumenPage(app).waitForExistence(timeout: 10), "the Lumen place did not show")
        search(app, "pendulum", submit: true)
        XCTAssertTrue(app.buttons["search.result"].firstMatch.waitForExistence(timeout: 20))
        hideKeyboard(app)
        capture("\(name)-results")
        for kind in ["pdf", "recording"] {
            XCTAssertTrue(app.descendants(matching: .any)["search.kind.\(kind)"].firstMatch.exists)
        }
        search(app, "zqxjv")
        XCTAssertTrue(app.descendants(matching: .any)["search.empty"].firstMatch.waitForExistence(timeout: 15))
        hideKeyboard(app)
        capture("\(name)-none")
        search(app, "")
        XCTAssertTrue(app.buttons["search.recent"].firstMatch.waitForExistence(timeout: 5))
        hideKeyboard(app)
        capture("\(name)-start")
    }

    @MainActor
    private func launch(_ arguments: [String], language: String = "en") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(language: language) + ["-demo.seed", "-search.recent", "()"] + arguments
        UITestLaunch.silenceLogs(app)
        app.launch()
        return app
    }

    @MainActor
    private func openSearch(_ app: XCUIApplication, lumenShell: Bool) {
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            let row = SidebarList.row(app, "sidebar.search")
            XCTAssertTrue(row.waitForExistence(timeout: 10), "no Search in the sidebar")
            row.tap()
        } else if lumenShell {
            let search = app.buttons["lumen.notes.search"].firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 10), "no Search button in Notes")
            search.tap()
        } else {
            PhoneLibrary.showNotes(app)
            let search = app.buttons["notes.search"].firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 10), "no Search on the Notes tab")
            search.tap()
        }
    }

    /// Replaces the field's text with `text`; `submit` presses Search, which keeps it as a recent search.
    @MainActor
    private func search(_ app: XCUIApplication, _ text: String, submit: Bool = false) {
        let field = app.searchFields["search.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "no search field")
        // Past the end of the words, in both directions: a tap on the words themselves put the caret before them in
        // Arabic, and the deletes below then left them in.
        // Again while a tab's transition still holds the focus back (iPhone, first tap after opening the tab).
        for _ in 0..<4 {
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)).tap()
            _ = app.keyboards.firstMatch.waitForExistence(timeout: 2)
            if (field.value(forKey: "hasKeyboardFocus") as? Bool) == true { break }
        }
        let current = (field.value as? String) ?? ""
        if !current.isEmpty, current != field.placeholderValue {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2))
        }
        if !text.isEmpty { field.typeText(text) }
        if submit { field.typeText("\n") }
    }

    /// The Lumen place, by its kind chips: the page's own container ("search.lumen", a scroll view) is not always
    /// in the accessibility tree on iOS 26 (r2: missing in one of three runs of the same steps).
    @MainActor
    private func lumenPage(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["search.kind.all"].firstMatch
    }

    /// The page scrolls the keyboard away (`scrollDismissesKeyboard`), so the screenshot shows the page.
    @MainActor
    private func hideKeyboard(_ app: XCUIApplication) {
        let window = app.windows.firstMatch
        let middle = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        if app.keyboards.firstMatch.exists {
            middle.press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)))
        }
        if app.keyboards.firstMatch.exists {
            middle.press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
        }
        sleep(1)
    }

    private func capture(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "lumen-search-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["LUMEN_SHOTS_DIR"], !dir.isEmpty {
            let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
            let url = URL(fileURLWithPath: dir).appendingPathComponent("\(device)-\(name).png")
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? screenshot.pngRepresentation.write(to: url)
        }
    }
}
