// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Captures the main screens, in English and in Arabic, as PNG files for
/// review: the library, a Markdown note, search and About. Runs only when the
/// SCREENSHOT_DIR environment variable is set (in CI through
/// TEST_RUNNER_SCREENSHOT_DIR). The test does not switch the appearance: set it
/// first with `xcrun simctl ui <device> appearance light|dark`, and pass the same
/// name in SCREENSHOT_APPEARANCE for the file names. On iPad the PNG is stored
/// in portrait orientation even though the app runs in landscape.
final class ScreenshotUITests: XCTestCase {
    private var outputDir: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("SCREENSHOT_DIR is not set")
        }
        outputDir = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
    }

    @MainActor
    func testCaptureMainScreens() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
        }

        // English, with the sample library.
        let app = launch(language: nil)
        // The open iPhone Duo has the iPad layout.
        let tablet = PhoneLibrary.usesTabletShell(app)
        showLibrary(app, isPad: tablet)
        try capture("library", app: app)

        openNote(app, query: "pendulum")
        try capture("markdown", app: app)
        app.buttons["markdown.back"].firstMatch.tap()

        showSearch(app, isPad: tablet)
        let field = app.searchFields["search.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "search field not found")
        field.tap()
        field.typeText("pendulum")
        XCTAssertTrue(app.buttons["search.result"].firstMatch.waitForExistence(timeout: 5), "no search result")
        sleep(1)
        try capture("search", app: app)

        if !tablet {
            // The keyboard from the search field covers the tab bar on iPhone.
            field.typeText(XCUIKeyboardKey.return.rawValue)
            // Today has the settings button on iPhone.
            PhoneTabs.tab(app, 0).tap()
        }
        app.buttons["settings.open"].firstMatch.tap()
        let about = app.buttons["settings.about"].firstMatch
        // About is the last row; the list only creates it once it scrolls into view.
        XCTAssertTrue(app.buttons["settings.language"].firstMatch.waitForExistence(timeout: 5), "Settings not shown")
        for _ in 0..<6 where !about.exists {
            app.swipeUp()
        }
        XCTAssertTrue(about.waitForExistence(timeout: 5), "About row not found")
        about.tap()
        XCTAssertTrue(app.staticTexts["about.coreVersion"].firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        try capture("about", app: app)
        app.terminate()

        // Arabic: the mirrored library and the Arabic sample note.
        let arabic = launch(language: "ar")
        showLibrary(arabic, isPad: tablet)
        try capture("ar-library", app: arabic)

        // The only note at the top level of the sample library is the Arabic one.
        let note = arabic.buttons["library.note"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5), "Arabic note not found")
        note.tap()
        XCTAssertTrue(arabic.buttons["markdown.back"].firstMatch.waitForExistence(timeout: 10), "editor not shown")
        sleep(1)
        try capture("ar-markdown", app: arabic)
    }

    /// Launches with the sample library in the given language, English if none.
    @MainActor
    private func launch(language: String?) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed"]
        // UI-15: past the first run, in a new library.
        app.launchArguments += UITestLaunch.fresh(language: language ?? "en")
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 10), "app did not start")
        return app
    }

    /// All notes: the iPad's first screen; on iPhone, Notes › All notes.
    @MainActor
    private func showLibrary(_ app: XCUIApplication, isPad: Bool) {
        if !isPad {
            // Tabs by position, so this works in every language.
            PhoneTabs.tab(app, 1).tap()
            let allNotes = app.buttons["notes.allNotes"].firstMatch
            XCTAssertTrue(allNotes.waitForExistence(timeout: 5), "All notes row not found")
            allNotes.tap()
        }
        // All notes lists notes, not folders (decision 4).
        XCTAssertTrue(app.buttons["library.notebook"].firstMatch.waitForExistence(timeout: 10), "library not shown")
        sleep(1)
    }

    /// Opens a note through the quick switcher.
    @MainActor
    private func openNote(_ app: XCUIApplication, query: String) {
        let switcher = app.buttons["library.quickSwitcher"].firstMatch
        XCTAssertTrue(switcher.waitForExistence(timeout: 5), "quick switcher button not found")
        switcher.tap()
        let field = app.searchFields["switcher.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "quick switcher not shown")
        field.typeText(query)
        let item = app.buttons["switcher.item"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "no match in the quick switcher")
        item.tap()
        XCTAssertTrue(app.buttons["markdown.back"].firstMatch.waitForExistence(timeout: 10), "editor not shown")
        // Let the keyboard settle, then hide it for a clean shot.
        sleep(1)
    }

    @MainActor
    private func showSearch(_ app: XCUIApplication, isPad: Bool) {
        if isPad {
            app.buttons["sidebar.search"].firstMatch.tap()
        } else {
            app.navigationBars.buttons.element(boundBy: 0).tap()
            let search = app.buttons["notes.search"].firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 5), "Search row not found")
            search.tap()
        }
    }

    @MainActor
    private func capture(_ name: String, app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let appearance = ProcessInfo.processInfo.environment["SCREENSHOT_APPEARANCE"] ?? "light"
        let shot = XCUIScreen.main.screenshot()

        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "\(device)-\(appearance)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)

        try shot.pngRepresentation.write(to: outputDir.appendingPathComponent("\(device)-\(appearance)-\(name).png"))
    }
}
