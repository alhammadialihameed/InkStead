// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The Markdown editor with its Lumen chrome (`-lumen.markdown`, Debug builds): the same controls as before, with the
/// same identifiers, in the title pill and the glass groups; the formatting bar; Note info beside the text or as a
/// sheet; a checked task says "Task done" with Undo, and Undo takes the check back.
final class LumenMarkdownUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @MainActor
    func testTheLumenEditorKeepsItsControls() throws {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-lumen.fresh"]
        app.launchArguments += ["-demo.seed"] + UITestLaunch.fresh() + ["-markdown.editorMode", "advanced", "-lumen.markdown"]
        UITestLaunch.silenceLogs(app)
        app.launch()

        // All notes, then a new note.
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneTabs.tab(app, 1).tap()
            let allNotes = app.buttons["notes.allNotes"].firstMatch
            XCTAssertTrue(allNotes.waitForExistence(timeout: 10), "All notes row not found")
            allNotes.tap()
        }
        let new = element(app, "library.new")
        XCTAssertTrue(new.waitForExistence(timeout: 10), "New menu not found")
        new.tap()
        let note = app.buttons["new.note"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5), "New note not in the menu")
        note.tap()

        XCTAssertTrue(app.buttons["markdown.back"].firstMatch.waitForExistence(timeout: 10), "editor not shown")
        for id in ["markdown.titleBar", "markdown.title", "markdown.undo", "markdown.info", "markdown.more", "markdown.formatting"] {
            XCTAssertTrue(element(app, id).waitForExistence(timeout: 5), "\(id) missing in the Lumen editor")
        }

        // A task, checked with a tap on its box: the toast offers Undo, which takes the check back.
        let text = app.textViews.firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        text.tap()
        text.typeText("- [ ] Milk\nBread")
        // The box is the "[ ]" after "- " on the first line; its place depends on the text inset, so a few points on
        // the line are tried until one checks it.
        let undo = element(app, "toast.action")
        for dy in [24.0, 32, 40, 18] where !undo.exists {
            text.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 24, dy: dy)).tap()
            _ = undo.waitForExistence(timeout: 2)
        }
        XCTAssertTrue(undo.waitForExistence(timeout: 3), "no Undo after checking the task")
        XCTAssertTrue((text.value as? String ?? "").contains("- [x] Milk"), "the box did not check the task")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Task done'")).firstMatch.exists,
                      "the toast says what happened")
        undo.tap()
        XCTAssertTrue((text.value as? String ?? "").contains("- [ ] Milk"), "Undo took the check back")

        // Note info: beside the text on an iPad, a sheet on an iPhone.
        app.buttons["markdown.info"].firstMatch.tap()
        XCTAssertTrue(element(app, "markdown.infoPanel").waitForExistence(timeout: 5), "Note info not shown")
    }
}
