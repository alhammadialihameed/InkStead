// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The Simple and Advanced editors (#184, owner decision 10A): Simple, pinned at launch, has no marks; Advanced (the default) shows the
/// Markdown with its views, the choice is kept per note, and Settings › Markdown sets the editor for every note.
final class MarkdownModesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    /// `simpleDefault` pins the device default to Simple for this launch (a launch argument wins over what an earlier
    /// run stored), so a test starts from the editor new notes get.
    @MainActor
    private func launch(simpleDefault: Bool = true) -> XCUIApplication {
        // The iPad in landscape, where its sidebar (with Settings) shows beside the content.
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-lumen.fresh"]
        app.launchArguments += ["-demo.seed"] + UITestLaunch.fresh()
        if simpleDefault {
            app.launchArguments += ["-markdown.editorMode", "simple"]
        }
        UITestLaunch.silenceLogs(app)
        app.launch()
        // Settings is in the sidebar in the tablet shell, which can still be hidden (b5c iPad: "app did not start").
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 10) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "app did not start")
        return app
    }

    @MainActor
    private func showLibrary(_ app: XCUIApplication) {
        guard !PhoneLibrary.usesTabletShell(app) else { return }
        PhoneTabs.tab(app, 1).tap()
        let allNotes = app.buttons["notes.allNotes"].firstMatch
        XCTAssertTrue(allNotes.waitForExistence(timeout: 5), "All notes row not found")
        allNotes.tap()
        // All notes lists notes only, no folders (decision 4): any tile, or the New menu of an empty library.
        let shown = app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN %@",
            ["library.notebook", "library.note", "library.file", "library.new"])).firstMatch
        XCTAssertTrue(shown.waitForExistence(timeout: 10), "library not shown")
    }

    @MainActor
    private func newNote(_ app: XCUIApplication) {
        let new = app.descendants(matching: .any).matching(identifier: "library.new").firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 10), "New menu not found")
        new.tap()
        let note = app.buttons["new.note"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5), "New note not in the menu")
        note.tap()
        XCTAssertTrue(app.buttons["markdown.back"].firstMatch.waitForExistence(timeout: 10), "editor not shown")
    }

    /// Opens a note of the sample through the quick switcher.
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
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @MainActor
    private func isSimple(_ app: XCUIApplication) -> Bool {
        let simple = element(app, "markdown.simpleBar")
        let advanced = element(app, "markdown.formatting")
        for _ in 0..<10 where !simple.exists && !advanced.exists {
            _ = simple.waitForExistence(timeout: 1)
        }
        XCTAssertNotEqual(simple.exists, advanced.exists, "one formatting bar, Simple's or Advanced's")
        return simple.exists
    }

    /// More › Editor, the card named `name`, Done.
    @MainActor
    private func chooseEditor(_ app: XCUIApplication, _ name: String, forEveryNote: Bool = false) {
        app.buttons["markdown.more"].firstMatch.tap()
        let item = app.buttons["markdown.editorMode"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "no Editor item in More")
        item.tap()
        XCTAssertTrue(app.buttons["editorMode.done"].firstMatch.waitForExistence(timeout: 5), "editor sheet not shown")
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "no \(name) card")
        card.tap()
        if forEveryNote {
            app.switches["editorMode.everyNote"].firstMatch.tap()
        }
        app.buttons["editorMode.done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["editorMode.done"].firstMatch.waitForNonExistence(timeout: 5), "editor sheet still open")
    }

    @MainActor
    private func back(_ app: XCUIApplication) {
        app.buttons["markdown.back"].firstMatch.tap()
        XCTAssertTrue(app.buttons["markdown.back"].firstMatch.waitForNonExistence(timeout: 10), "editor still open")
    }

    @MainActor
    func testANewNoteOpensInSimple() throws {
        let app = launch()
        showLibrary(app)
        newNote(app)
        XCTAssertTrue(isSimple(app), "a new note did not open in Simple")
        for id in ["simple.textStyles", "simple.bold", "simple.list", "simple.checklist", "simple.link"] {
            XCTAssertTrue(element(app, id).exists, "\(id) missing from the Simple bar")
        }
        // Simple has no views and no insert menu.
        XCTAssertFalse(element(app, "markdown.mode").exists, "views shown in Simple")
        XCTAssertFalse(element(app, "format.insert").exists, "insert menu shown in Simple")
        app.buttons["markdown.more"].firstMatch.tap()
        let item = app.buttons["markdown.editorMode"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "no Editor item in More")
        XCTAssertTrue(item.label.contains("Simple"), item.label)
    }

    /// "/" at the start of a line opens Insert at the caret; typing filters it and Return inserts the block in
    /// place of the "/query" (flow 3, M9).
    @MainActor
    func testSlashInsertsABlock() throws {
        let app = launch()
        showLibrary(app)
        newNote(app)
        XCTAssertTrue(isSimple(app))
        let text = app.textViews["markdown.text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5), "no text")
        text.tap()
        text.typeText("/")
        let popover = element(app, "markdown.slash")
        XCTAssertTrue(popover.waitForExistence(timeout: 5), "/ did not open Insert")
        XCTAssertTrue(element(app, "markdown.slash.table").exists, "no Table in the popover")
        XCTAssertTrue(element(app, "markdown.slash.code").exists, "no Code block in the popover")
        text.typeText("tab")
        XCTAssertTrue(element(app, "markdown.slash.code").waitForNonExistence(timeout: 5), "typing did not filter")
        XCTAssertTrue(element(app, "markdown.slash.table").exists, "Table filtered out")
        text.typeText("\n")
        XCTAssertTrue(popover.waitForNonExistence(timeout: 5), "the popover stayed open")
        let value = text.value as? String ?? ""
        XCTAssertTrue(value.contains("| Column | Column |"), "no table inserted: \(value)")
        XCTAssertFalse(value.contains("/tab"), "the /query stayed in the text")

        // A space closes it and leaves the text as typed.
        text.typeText("\n/x ")
        // Waited for: on the iPad Insert is a real popover and fades out (r6b iPad: still there right after the space).
        XCTAssertTrue(element(app, "markdown.slash").waitForNonExistence(timeout: 5), "a space did not close Insert")
        XCTAssertTrue((text.value as? String ?? "").contains("/x "), "the text is not as typed")
    }

    @MainActor
    func testAdvancedShowsTheMarkdownAndIsKeptPerNote() throws {
        let app = launch()
        showLibrary(app)
        openNote(app, query: "pendulum")
        // An earlier run may have left this note in Advanced.
        if !isSimple(app) { chooseEditor(app, "Simple") }
        XCTAssertTrue(isSimple(app), "the sample note did not open in Simple")

        chooseEditor(app, "Advanced")
        XCTAssertFalse(isSimple(app), "Advanced did not show its formatting bar")
        // Advanced has the views: Source shows the file as it is, front matter and all.
        // In the bar in a regular width; in More in a compact one: the iPhone, and the open Duo, whose editors take
        // their compact form beside the hinge (r7 Duo open: "no views in Advanced").
        let views = element(app, "markdown.mode")
        let inBar = views.waitForExistence(timeout: 3)
        if UIDevice.current.userInterfaceIdiom == .pad { XCTAssertTrue(inBar, "no views in Advanced on the iPad") }
        if inBar, views.elementType == .button {
            // With Lumen, a compact width or a large text size the views are a View menu in the bar, not a row of buttons.
            views.tap()
            let source = app.buttons["Source"].firstMatch
            XCTAssertTrue(source.waitForExistence(timeout: 5), "no Source in View")
            source.tap()
        } else if inBar {
            views.buttons["Source"].firstMatch.tap()
        } else {
            app.buttons["markdown.more"].firstMatch.tap()
            let source = app.buttons["Source"].firstMatch
            XCTAssertTrue(source.waitForExistence(timeout: 5), "no Source in More")
            source.tap()
        }
        let text = app.textViews["markdown.text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5), "no text")
        let value = text.value as? String ?? ""
        XCTAssertTrue(value.hasPrefix("---"), "Source does not show the front matter")
        XCTAssertTrue(value.contains("# "), "Source does not show the heading marks")

        // The note keeps Advanced; another note still opens in Simple.
        back(app)
        newNote(app)
        XCTAssertTrue(isSimple(app), "choosing Advanced for one note changed every note")
        back(app)
        openNote(app, query: "pendulum")
        XCTAssertFalse(isSimple(app), "the note did not keep Advanced")

        // Back to Simple, for the next run.
        chooseEditor(app, "Simple")
        XCTAssertTrue(isSimple(app))
    }

    @MainActor
    private func openMarkdownSettings(_ app: XCUIApplication) {
        if PhoneLibrary.usesTabletShell(app) {
            // Settings is in the sidebar, which can be hidden.
            LibraryTestSteps.showSidebar(app)
        } else {
            // Today has the settings button on iPhone.
            PhoneTabs.tab(app, 0).tap()
        }
        let settings = app.buttons["settings.open"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10), "no Settings")
        settings.tap()
        let group = app.buttons["settings.group.markdown"].firstMatch
        for _ in 0..<4 where !(group.exists && group.isHittable) {
            _ = group.waitForExistence(timeout: 2)
            if !group.isHittable { app.swipeUp() }
        }
        XCTAssertTrue(group.exists, "no Markdown group")
        group.tap()
        XCTAssertTrue(element(app, "settings.markdownEditor").waitForExistence(timeout: 5), "no default editor row")
    }

    @MainActor
    private func closeSettings(_ app: XCUIApplication) {
        let done = app.buttons["settings.done"].firstMatch
        if done.waitForExistence(timeout: 3) {
            done.tap()
        } else {
            app.swipeDown()
        }
        XCTAssertTrue(element(app, "settings.markdownEditor").waitForNonExistence(timeout: 5), "Settings still open")
    }

    @MainActor
    func testSettingsSetsTheEditorForEveryNote() throws {
        let app = launch(simpleDefault: false)
        openMarkdownSettings(app)
        let row = element(app, "settings.markdownEditor")
        let advanced = row.buttons["Advanced"].firstMatch
        let simple = row.buttons["Simple"].firstMatch
        XCTAssertTrue(advanced.exists && simple.exists, "no Simple and Advanced segments")
        advanced.tap()
        XCTAssertTrue(advanced.isSelected, "Advanced not chosen")
        closeSettings(app)

        showLibrary(app)
        newNote(app)
        XCTAssertFalse(isSimple(app), "a new note did not open in the editor from Settings")
        back(app)

        // Back to Simple, which the other tests here start from, for the next run.
        openMarkdownSettings(app)
        element(app, "settings.markdownEditor").buttons["Simple"].firstMatch.tap()
        XCTAssertTrue(element(app, "settings.markdownEditor").buttons["Simple"].firstMatch.isSelected, "Simple not chosen")
        closeSettings(app)
    }
}
