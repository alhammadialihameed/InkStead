// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The Markdown editor with its Lumen chrome (`-lumen.markdown`, Debug builds): the same controls as before, with the
/// same identifiers, in the title pill and the glass groups; the formatting bar; Note info beside the text or as a
/// sheet; a checked task says "Task done" with Undo, and Undo takes the check back.
final class LumenMarkdownUITests: XCTestCase {
    @MainActor
    func testLargestPanelTitlesKeepCloseAvailable() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        let app = XCUIApplication()
        app.launchArguments = UITestLaunch.fresh() + ["-lumen.markdown", "-UIPreferredContentSizeCategoryName",
                                                       "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let new = element(app, "library.new")
        XCTAssertTrue(new.waitForExistence(timeout: 10))
        new.tap()
        app.buttons["new.note"].firstMatch.tap()
        let info = app.buttons["markdown.info"].firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: 10))
        info.tap()
        let close = app.buttons["info.done"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        for title in ["Note info", "Graph"] {
            if title == "Graph" { app.buttons[title].firstMatch.tap() }
            let heading = app.staticTexts[title].firstMatch
            XCTAssertTrue(heading.waitForExistence(timeout: 5))
            XCTAssertLessThanOrEqual(heading.frame.maxY, close.frame.minY)
            XCTAssertTrue(close.isHittable)
            if title == "Graph" {
                let centre = element(app, "graph.center")
                let empty = element(app, "graph.empty")
                XCTAssertTrue(empty.waitForExistence(timeout: 5))
                XCTAssertTrue(centre.exists)
                XCTAssertLessThanOrEqual(centre.frame.maxY, empty.frame.minY)
            }
            if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
                try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir)
                    .appendingPathComponent("ipad-ax5-\(title).png"))
            }
        }
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
    }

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
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        for id in ["markdown.titleBar", "markdown.title", "markdown.mode", "markdown.info", "markdown.more", "markdown.formatting"] {
            XCTAssertTrue(element(app, id).waitForExistence(timeout: 5), "\(id) missing in the Lumen editor")
        }

        if !pad { app.buttons["markdown.more"].firstMatch.tap() }
        XCTAssertTrue(element(app, "markdown.undo").waitForExistence(timeout: 5))
        if !pad {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.6)).tap()
            XCTAssertTrue(element(app, "markdown.undo").waitForNonExistence(timeout: 5))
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

    @MainActor
    func testLiveTableEditsCellInPlaceAndUndoes() throws {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh() + ["-markdown.editorMode", "advanced", "-lumen.all"]
        UITestLaunch.silenceLogs(app)
        app.launch()

        if !PhoneLibrary.usesTabletShell(app) {
            PhoneTabs.tab(app, 1).tap()
            let allNotes = app.buttons["notes.allNotes"].firstMatch
            XCTAssertTrue(allNotes.waitForExistence(timeout: 10), "All notes row not found")
            allNotes.tap()
        }
        let new = element(app, "library.new")
        XCTAssertTrue(new.waitForExistence(timeout: 10), "New menu not found")
        new.tap()
        app.buttons["new.note"].firstMatch.tap()
        XCTAssertTrue(app.buttons["markdown.back"].firstMatch.waitForExistence(timeout: 10))

        let editor = app.textViews["markdown.text"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("Summary\n\n| Name | Value |\n| :-- | --: |\n| Carnot | 0.40 |\n\nAfter")
        // Move focus away from the table so the live table card draws.
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.05)).tap()

        let cell = app.textViews["markdown.table.cell.1.1"].firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 10), "live table cell did not appear")
        cell.tap()
        cell.typeText("|max")

        // Switch to Source to verify the core patched and escaped the pipe inside the cell only.
        let picker = element(app, "markdown.mode")
        if picker.buttons["Source"].firstMatch.exists {
            picker.buttons["Source"].firstMatch.tap()
        } else {
            picker.tap()
            app.buttons["Source"].firstMatch.tap()
        }
        let source = editor.value as? String ?? ""
        XCTAssertTrue(source.contains(#"\|max"#), "cell patch did not escape pipe: \(source)")
        XCTAssertTrue(source.contains("Summary") && source.contains("After"), "surrounding text changed: \(source)")

        // Undo reverts the cell edit cleanly.
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        if !pad { app.buttons["markdown.more"].firstMatch.tap() }
        app.buttons["markdown.undo"].firstMatch.tap()
        let undone = editor.value as? String ?? ""
        XCTAssertFalse(undone.contains(#"\|max"#), "undo did not revert cell edit: \(undone)")
    }
}
