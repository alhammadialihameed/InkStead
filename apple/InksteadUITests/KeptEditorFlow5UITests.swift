// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The owner's kept rows of Recording and search (flow 5) that run in the open editor: the quick switcher's commands
/// for the notebook in front ("This notebook"), and Convert to text › Insert into note. iPad: the switcher opens over
/// an open notebook from the tab strip's New tab.
final class KeptEditorFlow5UITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// Quick switcher: ">" shows "This notebook" above the app-wide commands, typed words filter it, and Export as PDF
    /// closes the switcher and opens the notebook's export sheet.
    @MainActor
    func testTheSwitcherRunsTheOpenNotebooksCommands() throws {
        let (app, _) = try openNotebook()
        let newTab = app.buttons["workspace.new"].firstMatch
        XCTAssertTrue(newTab.waitForExistence(timeout: 10), "no New tab in the tab strip")
        newTab.tap()
        let field = app.descendants(matching: .any)["switcher.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the switcher did not open")
        field.tap()
        app.typeText(">")
        let export = app.descendants(matching: .any)["switcher.context.exportPDF"].firstMatch
        XCTAssertTrue(export.waitForExistence(timeout: 5), "no Export as PDF for the open notebook")
        XCTAssertTrue(app.descendants(matching: .any)["switcher.context"].firstMatch.exists, "no This notebook header")
        XCTAssertTrue(app.descendants(matching: .any)["switcher.command.darkTheme"].firstMatch.exists, "the app-wide commands went")
        app.typeText("export")
        XCTAssertTrue(waitUntil { !app.descendants(matching: .any)["switcher.command.darkTheme"].firstMatch.exists },
                      "the commands are not filtered")
        XCTAssertFalse(app.descendants(matching: .any)["switcher.context.startRecording"].firstMatch.exists,
                       "Start recording is not filtered out")
        export.tap()
        XCTAssertTrue(waitUntil { !field.exists }, "the switcher stayed open")
        XCTAssertTrue(app.navigationBars["Export as PDF"].firstMatch.waitForExistence(timeout: 10),
                      "the notebook's export sheet did not open")
    }

    /// Convert to text › Insert into note: the ink stays, the toast offers Open note, and the note holds the words.
    @MainActor
    func testConvertToTextInsertsIntoANote() throws {
        let (app, canvas) = try openNotebook(readsAs: "pendulum swing")
        let count = selectAStroke(app, canvas)
        app.buttons["selection.more"].firstMatch.tap()
        let menu = app.descendants(matching: .any)["selection.moreMenu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "More did not open")
        let toText = app.buttons["selection.toText"].firstMatch
        if !toText.exists { menu.swipeUp() }
        XCTAssertTrue(toText.waitForExistence(timeout: 3), "no Convert to text in More")
        toText.tap()
        XCTAssertTrue(app.buttons["selection.toText.textBox"].firstMatch.waitForExistence(timeout: 3), "no Replace with text box")
        let insert = app.buttons["selection.toText.note"].firstMatch
        XCTAssertTrue(insert.waitForExistence(timeout: 3), "no Insert into note")
        insert.tap()
        let toast = app.descendants(matching: .any)["editor.toast"].firstMatch
        XCTAssertTrue(toast.waitForExistence(timeout: 10), "no toast after Insert into note")
        XCTAssertEqual(strokes(canvas), count, "Insert into note took the ink away")
        let open = app.descendants(matching: .any)["editor.toast.action"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 3), "the toast has no Open note")
        open.tap()
        let text = app.textViews["markdown.text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 15), "Open note did not open the note")
        XCTAssertTrue(waitUntil { (text.value as? String ?? "").contains("pendulum swing") },
                      "the note doesn't hold the words: \(text.value ?? "")")
    }

    // MARK: Steps

    @MainActor
    private func openNotebook(readsAs words: String? = nil) throws -> (XCUIApplication, XCUIElement) {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor and its tab strip")
        // Portrait: the strokes below land on empty paper of the welcome page.
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always", "-canvas.lassoMode", "freeform", "-ui.theme", "light"]
        if let words { app.launchArguments += ["-handwriting.readsAs", words] }
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 30), "canvas not shown")
        return (app, canvas)
    }

    /// Draws a stroke low on the page, picks the lasso and taps the stroke; the count of strokes after.
    @MainActor
    private func selectAStroke(_ app: XCUIApplication, _ canvas: XCUIElement) -> Int {
        let before = strokes(canvas)
        EditorPage.point(canvas, 0.3, 0.75).press(forDuration: 0.05, thenDragTo: EditorPage.point(canvas, 0.6, 0.75))
        XCTAssertTrue(waitUntil { self.strokes(canvas) == before + 1 }, "the stroke was not kept")
        app.buttons["tool.lasso"].firstMatch.tap()
        EditorPage.point(canvas, 0.45, 0.75).tap()
        XCTAssertTrue(app.otherElements["selectionBar"].firstMatch.waitForExistence(timeout: 5), "no menu after the lasso tap")
        return before + 1
    }

    private func strokes(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        return Int(value.split(separator: " ").first ?? "") ?? -1
    }

    @MainActor
    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
    }
}
