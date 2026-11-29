// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Nothing on the hinge (docs/design-system/folds.md): on the iPhone Duo open or half open, no control and no line
/// of text reaches over the fold, in the library, the notebook editor and the Markdown editor. Run with the Duo
/// half open (and again open); on the cover and on other devices it skips.
final class FoldUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "the hinge is the iPhone Duo's")
        // Upright: the app is portrait only on iPhone; a turn left by an earlier test turns only the tests' frames,
        // and the fold line with them (run 4: the library "on the fold" at the wrong line).
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
    }

    @MainActor
    private func launch() throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo.seed"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        try XCTSkipUnless(PhoneLibrary.usesTabletShell(app), "the Duo is closed, or this is not a Duo")
        return app
    }

    /// The fold: the middle of the window, across its longer side.
    @MainActor
    private func fold(_ app: XCUIApplication) -> (vertical: Bool, at: CGFloat) {
        let window = app.windows.firstMatch.frame
        return window.width >= window.height ? (true, window.midX) : (false, window.midY)
    }

    /// The hittable controls and texts that reach over the fold by more than a point, by id or label.
    @MainActor
    private func onTheFold(_ app: XCUIApplication) -> [String] {
        let line = fold(app)
        let queries = [app.buttons, app.textFields, app.searchFields, app.sliders, app.switches, app.staticTexts]
        return queries.flatMap { query in
            query.allElementsBoundByIndex.compactMap { element -> String? in
                guard element.exists, element.isHittable else { return nil }
                let frame = element.frame
                guard frame.width > 0, frame.height > 0 else { return nil }
                let (low, high) = line.vertical ? (frame.minX, frame.maxX) : (frame.minY, frame.maxY)
                guard low < line.at - 1, high > line.at + 1 else { return nil }
                return element.identifier.isEmpty ? element.label : element.identifier
            }
        }
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    func testTheLibraryKeepsOffTheFold() throws {
        let app = try launch()
        // Any tile: All notes lists every note, newest first, so a notebook may be further down (decision 4).
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier IN %@", ["library.notebook", "library.note", "library.file"])).firstMatch.waitForExistence(timeout: 20),
                      "All notes not shown beside the sidebar")
        attach(app, "library")
        XCTAssertEqual(onTheFold(app), [], "on the fold in the library")
    }

    @MainActor
    func testTheNotebookEditorKeepsOffTheFold() throws {
        let app = try launch()
        PhoneLibrary.openNotebook(app)
        // The compact tray: the pen button.
        XCTAssertTrue(app.buttons["tool.fan"].waitForExistence(timeout: 10), "no compact tray on the fold")
        attach(app, "notebook")
        XCTAssertEqual(onTheFold(app), [], "on the fold in the notebook editor")
    }

    @MainActor
    func testTheMarkdownEditorKeepsOffTheFold() throws {
        let app = try launch()
        let switcher = app.buttons["library.quickSwitcher"].firstMatch
        XCTAssertTrue(switcher.waitForExistence(timeout: 10), "quick switcher button not found")
        switcher.tap()
        let field = app.searchFields["switcher.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "quick switcher not shown")
        field.typeText("pendulum")
        let item = app.buttons["switcher.item"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "no match in the quick switcher")
        item.tap()
        XCTAssertTrue(app.buttons["markdown.back"].firstMatch.waitForExistence(timeout: 10), "editor not shown")
        attach(app, "markdown")
        XCTAssertEqual(onTheFold(app), [], "on the fold in the Markdown editor")
    }
}
