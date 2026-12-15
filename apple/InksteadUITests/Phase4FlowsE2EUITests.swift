// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The Phase 4 gate's end-to-end walks: one test per Apple flow whose main path has no single test on main yet, each
/// from launch to the end of the path, on an iPad (landscape) and on an iPhone (the open iPhone Duo takes the iPad
/// path, `PhoneLibrary.usesTabletShell`). Flows walked elsewhere are listed in the Phase 4 e2e table: 3 Markdown
/// Simple has its test in MarkdownModesUITests; 5 Recording, 6 Flashcards, 7 Sync, 8 Settings, 11 Onboarding and
/// 14 Smart notes in Flow5/6/7/8/11/14E2EUITests, with their branches.
///
/// The simulator has no Apple Pencil (finger drawing is forced with `-pen.fingerDrawing always`), no document camera
/// (`-scan.samples`), a microphone that records silence, no Face ID or passcode, and no AI engine: where a step needs
/// one of those, the test says so and stops there with XCTSkip.
final class Phase4FlowsE2EUITests: XCTestCase {
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    // MARK: Flow 1, Library

    /// Library → New › Notebook → the new notebook opens → Back → All notes lists it beside the sample.
    @MainActor
    func testFlow1LibraryNewNotebookOpensAndIsListed() {
        let app = launch()
        showAllNotes(app)
        let notebooks = app.buttons.matching(identifier: "library.notebook")
        XCTAssertTrue(notebooks.firstMatch.waitForExistence(timeout: 15), "the new library has no sample notebook")

        EditorPage.openNewNotebook(app)
        // Wide Lumen trays move the page count out of the title into a navigation button.
        let page = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier IN %@", ["editor.pageNumber", "editor.pagePill"])
        ).firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 15), "the new notebook did not open")
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 10), "no page in the new notebook")
        let title = app.staticTexts["editor.title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the new notebook has no title")
        let name = title.label
        XCTAssertFalse(name.isEmpty, "the new notebook has an empty title")

        app.buttons["editor.back"].firstMatch.tap()
        // By its name: All notes is a lazy grid, newest first, so a count of tiles counts only what is on screen.
        let listed = notebooks.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(listed.waitForExistence(timeout: 10), "All notes does not list \(name)")
    }

    // MARK: Flow 2, Editor

    /// Library → open the sample → write a stroke → Back (saved) → quit → launch again → the stroke is still there.
    @MainActor
    func testFlow2EditorWriteIsSavedAcrossALaunch() {
        let app = launch(["-pen.fingerDrawing", "always"])
        var canvas = PhoneLibrary.openNotebook(app)
        let before = strokes(canvas)
        XCTAssertGreaterThanOrEqual(before, 0, "the canvas tells no stroke count")

        EditorPage.point(app, canvas, 0.3, 0.2).press(forDuration: 0.1, thenDragTo: EditorPage.point(app, canvas, 0.7, 0.25))
        XCTAssertTrue(waitUntil { self.strokes(canvas) == before + 1 }, "the stroke was not added: \(strokes(canvas))")
        XCTAssertTrue(app.buttons["editor.undo"].firstMatch.isEnabled, "the stroke is not on the undo stack")

        // Back saves the notebook and closes it.
        app.buttons["editor.back"].firstMatch.tap()
        XCTAssertTrue(app.buttons["library.notebook"].firstMatch.waitForExistence(timeout: 10), "Back did not reach the library")

        // The same library again: no reset this time.
        app.terminate()
        app.launchArguments.removeAll { $0 == "-library.reset" }
        app.launch()
        canvas = app.otherElements["editor.canvas"].firstMatch
        if !canvas.waitForExistence(timeout: 5) { canvas = PhoneLibrary.openNotebook(app) }
        XCTAssertTrue(waitUntil(timeout: 10) { self.strokes(canvas) == before + 1 },
                      "the stroke was not saved: \(strokes(canvas)) strokes, \(before + 1) expected")
    }

    // MARK: Flow 4, PDF and ePub

    /// Library → the PDF → a long press selects a line → a highlight color → Back → open it again → the highlight is
    /// still on the line, as a highlight.
    @MainActor
    func testFlow4PDFHighlightIsKeptAfterClosing() {
        let app = launch(["-demo.coreGaps"])
        // The file tile only: a note can carry the same word (r16).
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: "Mechanics"), "the PDF is not in the library")
        waitForPDF(app)

        let pages = app.descendants(matching: .any)["pdf.pages"].firstMatch
        let line = pages.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.2))
        line.press(forDuration: 1.0)
        let bar = app.descendants(matching: .any)["pdf.selectionBar"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "a long press on a line shows no selection bar")
        let color = bar.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "pdf.highlight.")).firstMatch
        XCTAssertTrue(color.exists, "no highlight colors in the selection bar")
        color.tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5), "the selection bar stayed after highlighting")

        // A color opens the mark editor. Back is behind the sheet on a phone.
        let done = app.buttons["pdf.highlight.done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))

        // Closed and opened again: the mark is kept.
        app.buttons["pdf.back"].firstMatch.tap()
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: "Mechanics"), "Back did not reach the library")
        waitForPDF(app)
        // The mark itself, wherever the reopened page put it (the reader restores its own scroll and zoom).
        let mark = app.descendants(matching: .any)["pdf.mark"].firstMatch
        XCTAssertTrue(mark.waitForExistence(timeout: 10), "the highlight is gone after the PDF closed")
        mark.tap()
        let kind = app.otherElements["pdf.highlight.kind"].firstMatch
        XCTAssertTrue(kind.waitForExistence(timeout: 5), "the highlight is gone after the PDF closed")
        XCTAssertTrue(kind.buttons["Highlight"].isSelected, "the mark is not a highlight")
        done.tap()
        XCTAssertTrue(kind.waitForNonExistence(timeout: 5), "the mark's menu stayed open")
    }

    // MARK: Flow 9, Tasks

    /// Tasks → New task → a name, due today → Add task → the task is listed → its box ticks it off.
    @MainActor
    func testFlow9NewTaskIsListedAndTicked() {
        let app = launch()
        if PhoneLibrary.usesTabletShell(app) {
            // The sidebar list scrolls only with a press and a slow drag inside it (SidebarList).
            LibraryTestSteps.showSidebar(app)
            let tasks = SidebarList.row(app, "sidebar.tasks")
            XCTAssertTrue(tasks.waitForExistence(timeout: 5), "Tasks not in the sidebar")
            tasks.tap()
        } else {
            PhoneTabs.tab(app, "Tasks").tap()
        }

        let new = app.buttons["tasks.new"].firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 10), "no New task on Tasks")
        new.tap()
        let field = app.descendants(matching: .any)["tasks.new.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "New task did not open")
        field.tap()
        let name = "Buy graph paper"
        app.typeText(name)
        let add = app.buttons["tasks.new.add"].firstMatch
        XCTAssertTrue(add.isEnabled, "Add task stays off with a name")
        add.tap()

        let rows = app.descendants(matching: .any).matching(identifier: "tasks.row")
        let row = rows.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the new task is not listed")
        let open = row.label
        // The box is its own button ("Mark as done") on the row's line. By place it missed on an iPad, where the row's
        // element spans the whole cell and its content starts 300 pt in (train 6 part 9); the old tap stays as fallback.
        let rowFrame = row.frame
        let box = app.buttons.matching(NSPredicate(format: "label IN %@", ["Mark as done", "Mark as not done"]))
            .allElementsBoundByIndex.first { $0.frame.midY > rowFrame.minY && $0.frame.midY < rowFrame.maxY }
        if let box { box.tap() } else {
            row.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 26, dy: 0)).tap()
        }
        let unchanged = rows.matching(NSPredicate(format: "label == %@", open)).firstMatch
        XCTAssertTrue(unchanged.waitForNonExistence(timeout: 5), "the task was not ticked off")
    }

    // MARK: Flow 10, Scan and OCR

    /// New › Scan (sample pages; the simulator has no document camera) → Save as a PDF with Recognize text → the PDF
    /// opens → its search finds a word read from the scan.
    @MainActor
    func testFlow10ScanSaveAndFindTheRecognizedText() {
        let app = launch(["-scan.samples"])
        showAllNotes(app)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "library.new").firstMatch.waitForExistence(timeout: 10),
                      "no New in the library")
        // New › More › Scan document; by its words where a nested menu hides the id (the iPhone, the open Duo).
        LibraryTestSteps.newItem(app, "new.scan").tap()

        let save = app.buttons["scan.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 20), "Review scan not shown")
        save.tap()
        let go = app.buttons["scan.save.go"].firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 5), "the save sheet did not open")
        go.tap()
        XCTAssertTrue(app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20), "the PDF did not open")

        // Search: in the title bar on an iPad, in More on a phone.
        let search = app.buttons["pdf.search"].firstMatch
        if search.waitForExistence(timeout: 3) {
            search.tap()
        } else {
            app.buttons["pdf.more"].firstMatch.tap()
            let item = app.buttons["pdf.more.search"].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), "no Search in the reader")
            item.tap()
        }
        let field = app.searchFields["pdf.search.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no search field")
        field.tap()
        field.typeText("Results")
        // The count fills in as the pages are read.
        let found = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "^[1-9][0-9]* results?$")).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 150), "the scan's words are not found: text not recognized")
    }

    // MARK: Flow 12, Ink tools

    /// A new notebook → the pen writes a stroke → the eraser cuts it in two → Undo puts it back whole.
    @MainActor
    func testFlow12PenEraserAndUndo() {
        let app = launch(["-pen.fingerDrawing", "always"])
        showAllNotes(app)
        EditorPage.openNewNotebook(app)
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 15), "the new notebook did not open")
        let before = strokes(canvas)
        XCTAssertGreaterThanOrEqual(before, 0, "the canvas tells no stroke count")

        drag(app, canvas, from: CGVector(dx: 0.2, dy: 0.4), to: CGVector(dx: 0.7, dy: 0.4))
        XCTAssertTrue(waitUntil { self.strokes(canvas) == before + 1 }, "the pen kept no stroke: \(strokes(canvas))")

        // The precise eraser, down through the middle: two pieces.
        pick(app, "tool.eraser")
        drag(app, canvas, from: CGVector(dx: 0.45, dy: 0.3), to: CGVector(dx: 0.45, dy: 0.5))
        XCTAssertTrue(waitUntil { self.strokes(canvas) == before + 2 }, "the eraser did not cut the stroke: \(strokes(canvas))")
        Thread.sleep(forTimeInterval: 0.5)
        app.buttons["editor.undo"].firstMatch.tap()
        XCTAssertTrue(waitUntil { self.strokes(canvas) == before + 1 }, "Undo did not bring the stroke back whole: \(strokes(canvas))")
    }

    // MARK: Flow 13, Trash

    /// All notes → an item's menu → Delete → Trash lists it → Restore → back in All notes.
    @MainActor
    func testFlow13DeleteThenRestoreFromTrash() {
        let app = launch()
        showAllNotes(app)
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 15), "no notebook in All notes")
        let name = String(notebook.label.prefix(while: { $0 != "," }))
        notebook.press(forDuration: 1.2)
        // `item.trash` once the library's item menu says Move to trash (#771); Delete before that.
        let delete = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label IN %@",
                                                      "item.trash", ["Delete", "Move to trash"])).firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "no Delete in the item menu")
        delete.tap()
        let same = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "library.notebook", name)).firstMatch
        XCTAssertTrue(same.waitForNonExistence(timeout: 5), "\(name) stayed in All notes")

        openTrash(app)
        let item = app.descendants(matching: .any).matching(identifier: "trash.item").firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10), "the Trash does not list \(name)")
        item.press(forDuration: 1.2)
        let restore = app.buttons["trash.restore"].firstMatch
        XCTAssertTrue(restore.waitForExistence(timeout: 5), "no Restore in the item's menu")
        restore.tap()
        XCTAssertTrue(item.waitForNonExistence(timeout: 5), "the item stayed in the Trash")

        showAllNotes(app)
        XCTAssertTrue(same.waitForExistence(timeout: 10), "\(name) is not back in All notes")
    }

    // MARK: Steps

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += extra + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        // Settings is in the sidebar in the tablet shell, which can be hidden.
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 10) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "app did not start")
        return app
    }

    /// All notes: the sidebar's place in the iPad layout, the Notes tab's row on a phone.
    @MainActor
    private func showAllNotes(_ app: XCUIApplication) {
        if PhoneLibrary.usesTabletShell(app) {
            let library = app.buttons["workspace.library"]
            if library.exists, library.isHittable { library.tap() }
            LibraryTestSteps.showAllNotes(app)
            return
        }
        let allNotes = app.buttons["notes.allNotes"].firstMatch
        if !allNotes.exists {
            // Somewhere down the Notes stack: back to its home.
            for _ in 0..<3 where !allNotes.exists && app.buttons["BackButton"].firstMatch.exists {
                PhoneLibrary.back(app)
            }
        }
        PhoneLibrary.showNotes(app)
        allNotes.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "library.new").firstMatch.waitForExistence(timeout: 10),
                      "All notes did not open")
    }

    @MainActor
    private func openTrash(_ app: XCUIApplication) {
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            let trash = SidebarList.row(app, "sidebar.trash")
            XCTAssertTrue(trash.waitForExistence(timeout: 5), "no Trash in the sidebar")
            trash.tap()
            return
        }
        // The Notes home ends with Trash.
        PhoneLibrary.back(app)
        let trash = app.buttons["notes.trash"].firstMatch
        let bar = app.tabBars.firstMatch
        func clear() -> Bool {
            guard trash.exists else { return false }
            let bottom = bar.exists && bar.frame.height > 0 ? bar.frame.minY : app.windows.firstMatch.frame.maxY
            return trash.frame.maxY <= bottom - 4
        }
        for _ in 0..<6 where !clear() { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(trash.exists, "no Trash on the Notes home")
        trash.tap()
    }

    @MainActor
    private func waitForPDF(_ app: XCUIApplication) {
        let opened = app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20)
        if !opened, app.descendants(matching: .any)["pdf.damaged"].exists {
            XCTFail("PDFium missing: this build has no PDF engine (apple/scripts/fetch-pdfium.sh, then generate.sh)")
        }
        XCTAssertTrue(opened, "the PDF did not open")
        XCTAssertTrue(app.descendants(matching: .any)["pdf.pages"].firstMatch.waitForExistence(timeout: 10), "no pages in the reader")
    }

    /// A tool from the tray on an iPad, from the fan the pen button opens on a phone.
    @MainActor
    private func pick(_ app: XCUIApplication, _ id: String) {
        let fan = app.buttons["tool.fan"].firstMatch
        if fan.exists, fan.isHittable { fan.tap() }
        let tool = app.buttons[id].firstMatch
        XCTAssertTrue(tool.waitForExistence(timeout: 5), "\(id) is not in the tools")
        tool.tap()
    }

    @MainActor
    private func drag(_ app: XCUIApplication, _ canvas: XCUIElement, from: CGVector, to: CGVector) {
        EditorPage.point(app, canvas, from.dx, from.dy).press(forDuration: 0.05, thenDragTo: EditorPage.point(app, canvas, to.dx, to.dy))
    }

    /// The page's stroke count, as the canvas tells VoiceOver ("N strokes…", or "Empty page" in any language).
    @MainActor
    private func strokes(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        if let count = Int(value.split(separator: " ").first ?? "") { return count }
        return value.isEmpty ? -1 : 0
    }

    /// Polls `condition` on the main actor until it holds or `timeout` passes. Not an NSPredicate block: that runs
    /// off the main actor, and the conditions read XCUIElements (Swift 6).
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
