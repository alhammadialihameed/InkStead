// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Opens a notebook from All notes, draws a stroke with a synthesized touch,
/// then undoes and redoes it. The simulator has no Apple Pencil, so the test
/// turns on finger drawing through the launch arguments (PEN-04 "always").
final class DrawingUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The iPad tests turn the simulator to landscape; put it back.
    override func tearDown() {
        MainActor.assumeIsolated {
            XCUIDevice.shared.orientation = .portrait
        }
        super.tearDown()
    }

    @MainActor
    func testDrawUndoRedo() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
        }

        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always"]
        // UI-15: past the first run, in a new library with only the sample.
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()

        if !PhoneLibrary.usesTabletShell(app) {
            PhoneTabs.tab(app, "Notes").tap()
            let allNotes = app.buttons["notes.allNotes"].firstMatch
            XCTAssertTrue(allNotes.waitForExistence(timeout: 5), "All notes row not found")
            allNotes.tap()
        }

        // A new library starts with one notebook.
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        notebook.tap()

        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "canvas not shown")
        let before = strokes(canvas)

        let start = EditorPage.point(canvas, 0.3, 0.2)
        let end = EditorPage.point(canvas, 0.7, 0.25)
        start.press(forDuration: 0.1, thenDragTo: end)
        XCTAssertTrue(wait(for: canvas, strokes: before + 1), "the stroke was not added")

        let undo = app.buttons["editor.undo"].firstMatch
        XCTAssertTrue(undo.isEnabled)
        undo.tap()
        XCTAssertTrue(wait(for: canvas, strokes: before), "undo did not remove the stroke")

        app.buttons["editor.redo"].firstMatch.tap()
        XCTAssertTrue(wait(for: canvas, strokes: before + 1), "redo did not bring the stroke back")

        // The pen box opens from the color button in the tray (or the phone's fan).
        if !isPad {
            app.buttons["tool.fan"].tap()
        }
        app.buttons["tool.penBox"].firstMatch.tap()
        XCTAssertTrue(app.buttons["penBox.save"].firstMatch.waitForExistence(timeout: 5), "pen box did not open")
    }

    @MainActor
    func testAddPageFromThePaperPicker() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
        }
        let app = XCUIApplication()
        // UI-15: past the first run, in a new library with only the sample.
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneTabs.tab(app, "Notes").tap()
            app.buttons["notes.allNotes"].firstMatch.tap()
        }
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10))
        notebook.tap()

        let pageNumber = app.staticTexts["editor.pageNumber"].firstMatch
        XCTAssertTrue(pageNumber.waitForExistence(timeout: 10))
        let countBefore = pageCount(pageNumber.label)

        // "More" is a menu: XCUITest sees it as a pop-up button, not a button.
        let more = app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "More menu not found")
        more.tap()
        let addPage = app.buttons["editor.addPage"].firstMatch
        XCTAssertTrue(addPage.waitForExistence(timeout: 5), "Add page not in the menu")
        addPage.tap()
        let grid = app.buttons["template.grid"].firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 5), "paper picker not shown")
        // e2-addpage: one Cancel, in words, in the header; Where as one control.
        XCTAssertEqual(app.buttons["template.close"].firstMatch.label, "Cancel")
        let place = app.descendants(matching: .any)["template.where"].firstMatch
        XCTAssertTrue(place.exists, "no Where control")
        if !isPad, app.windows.firstMatch.frame.width < 700 {
            // On a phone the options go under the papers, one column (e2-phone-addpage).
            XCTAssertGreaterThan(place.frame.minY, grid.frame.minY, "the options sit beside the papers on a phone")
        }
        grid.tap()
        app.buttons["template.confirm"].firstMatch.tap()

        let expected = NSPredicate { _, _ in self.pageCount(pageNumber.label) == countBefore + 1 }
        let added = XCTNSPredicateExpectation(predicate: expected, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [added], timeout: 5), .completed, "page was not added")

        // Delete page asks nothing; the toast offers Undo, which brings the page back (#274, e2-toast).
        func deleteThePage() {
            more.tap()
            let delete = app.buttons["editor.deletePage"].firstMatch
            XCTAssertTrue(delete.waitForExistence(timeout: 5), "Delete page not in the menu")
            delete.tap()
            let removed = NSPredicate { _, _ in self.pageCount(pageNumber.label) == countBefore }
            XCTAssertEqual(
                XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: removed, object: nil)], timeout: 5),
                .completed, "the added page was not deleted"
            )
        }
        deleteThePage()
        // The toast names the page it deleted ("Page 49 deleted").
        let said = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "Page [0-9]+ deleted")).firstMatch
        XCTAssertTrue(said.waitForExistence(timeout: 3), "the toast doesn't name the page")
        let undo = app.buttons["editor.toast.action"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 3), "the toast has no Undo")
        XCTAssertEqual(undo.label, "Undo")
        undo.tap()
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in self.pageCount(pageNumber.label) == countBefore + 1 }, object: nil)], timeout: 5),
            .completed, "Undo did not bring the page back")
        // Leave the notebook as it was: delete the page the test added.
        deleteThePage()
    }

    /// e2-panel-pages: the Pages panel has Add page and Overview side by side at its foot and no grid or
    /// list switch (Ali, 2026-11-26); Overview opens the page overview. iPad.
    @MainActor
    func testThePagesPanelHasAddPageAndOverviewAtItsFoot() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("the Pages panel beside the page is on iPad") }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        notebook.tap()
        let pages = app.buttons["editor.pages"].firstMatch
        XCTAssertTrue(pages.waitForExistence(timeout: 10), "no Pages in the title bar")
        if !app.buttons["pages.add"].exists { pages.tap() }
        let add = app.buttons["pages.add"].firstMatch, overview = app.buttons["pages.overview"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5), "no Add page at the foot")
        XCTAssertTrue(overview.exists, "no Overview at the foot")
        XCTAssertEqual(add.frame.midY, overview.frame.midY, accuracy: 2, "Add page and Overview are not side by side")
        XCTAssertFalse(app.buttons["pages.layout"].exists, "the grid or list switch is still there")
        overview.tap()
        XCTAssertTrue(app.buttons["overview.select"].firstMatch.waitForExistence(timeout: 5), "Overview didn't open the page overview")
    }

    /// PAG-08, #278: More › Page overview shows every page; Select picks pages for the bar at the
    /// bottom (`e2-overview`, `e2-overview-select`). iPad and iPhone.
    @MainActor
    func testPageOverviewSelectsDuplicatesAndDeletes() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneTabs.tab(app, "Notes").tap()
            app.buttons["notes.allNotes"].firstMatch.tap()
        }
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10))
        notebook.tap()
        let pageNumber = app.staticTexts["editor.pageNumber"].firstMatch
        XCTAssertTrue(pageNumber.waitForExistence(timeout: 10))
        let count = pageCount(pageNumber.label)

        app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch.tap()
        let overviewRow = app.buttons["editor.overview"].firstMatch
        XCTAssertTrue(overviewRow.waitForExistence(timeout: 5))
        overviewRow.tap()
        // Pages are buttons, and toggles while selecting: find them by id.
        func tile(_ n: Int) -> XCUIElement { app.descendants(matching: .any).matching(identifier: "overview.page.\(n)").firstMatch }
        let first = tile(1)
        XCTAssertTrue(first.waitForExistence(timeout: 5), "the overview did not open")
        XCTAssertTrue(tile(count).exists, "not every page is in the overview")
        for id in ["overview.select", "overview.done"] {
            XCTAssertGreaterThanOrEqual(app.buttons[id].frame.height, 44 - 0.01, "\(id) is under 44 pt")
        }

        func pages() -> Int {
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'overview.page.'")).count
        }
        app.buttons["overview.select"].tap()
        first.tap()
        tile(2).tap()
        XCTAssertTrue(app.staticTexts["2 selected"].waitForExistence(timeout: 3), "the title does not count the selection")
        app.buttons["overview.duplicate"].tap()
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in pages() == count + 2 }, object: nil)], timeout: 5), .completed, "Duplicate made no copies")

        // Delete the two copies (pages 2 and 4: each copy follows its page).
        tile(2).tap()
        tile(4).tap()
        let delete = app.buttons["overview.delete"]
        XCTAssertGreaterThanOrEqual(delete.frame.height, 44, "Delete is under 44 pt")
        delete.tap()
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in pages() == count }, object: nil)], timeout: 5), .completed, "Delete left the copies")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "page-overview"
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertTrue(app.buttons["pages.deleted"].firstMatch.waitForExistence(timeout: 3), "no Deleted pages at the end")

        app.buttons["overview.done"].tap()
        XCTAssertFalse(app.buttons["overview.done"].waitForExistence(timeout: 2), "Done did not close the overview")
        XCTAssertEqual(pageCount(pageNumber.label), count)
    }

    /// #287, `e2-overview-select`: Move to › New notebook… moves the chosen page out; Undo brings it back.
    @MainActor
    func testPageOverviewMovesPagesToANewNotebook() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneTabs.tab(app, "Notes").tap()
            app.buttons["notes.allNotes"].firstMatch.tap()
        }
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10))
        notebook.tap()
        let pageNumber = app.staticTexts["editor.pageNumber"].firstMatch
        XCTAssertTrue(pageNumber.waitForExistence(timeout: 10))
        let count = pageCount(pageNumber.label)

        app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch.tap()
        app.buttons["editor.overview"].firstMatch.tap()
        XCTAssertTrue(app.buttons["overview.select"].waitForExistence(timeout: 5))
        app.buttons["overview.select"].tap()
        app.descendants(matching: .any).matching(identifier: "overview.page.\(count)").firstMatch.tap()
        let moveTo = app.buttons["overview.moveTo"].firstMatch
        XCTAssertGreaterThanOrEqual(moveTo.frame.height, 44, "Move to is under 44 pt")
        moveTo.tap()
        let newNotebook = app.buttons["New notebook…"].firstMatch
        XCTAssertTrue(newNotebook.waitForExistence(timeout: 3), "no New notebook… in Move to")
        newNotebook.tap()
        // An alert's field and buttons are found through the alert.
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 3), "no New notebook alert")
        let name = alert.textFields.firstMatch
        name.tap()
        name.typeText("Lab reports")
        alert.buttons["Move"].firstMatch.tap()
        // The Undo shows over the overview.
        let undo = app.buttons["overview.toast.action"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 3), "no Undo after Move to")
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "overview.page.\(count)").firstMatch.exists,
                       "the page is still here")
        undo.tap()
        app.buttons["overview.done"].firstMatch.tap()
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in self.pageCount(pageNumber.label) == count }, object: nil)], timeout: 5),
            .completed, "Undo did not bring the page back")
    }

    /// #278, `e2-replay`: More › Replay strokes swaps the tray for the replay bar: play and pause,
    /// the timeline, the speed (1× to 8×) and close, each 44 pt.
    @MainActor
    func testReplayStrokesBar() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneTabs.tab(app, "Notes").tap()
            app.buttons["notes.allNotes"].firstMatch.tap()
        }
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10))
        notebook.tap()
        XCTAssertTrue(app.staticTexts["editor.pageNumber"].firstMatch.waitForExistence(timeout: 10))

        app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch.tap()
        let row = app.buttons["editor.replay"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "no Replay strokes in More")
        row.tap()
        let close = app.buttons["replay.close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5), "the replay bar did not open")
        XCTAssertEqual(close.label, "Stop replay")
        for id in ["replay.play", "replay.close"] {
            let frame = app.buttons[id].firstMatch.frame
            XCTAssertGreaterThanOrEqual(min(frame.width, frame.height), 44 - 0.01, "\(id) is \(frame.size)")
        }
        XCTAssertFalse(app.buttons["tool.ballpoint"].exists, "the tray is still there")
        // The title bar says what is going on (e2-replay).
        XCTAssertTrue(app.staticTexts["editor.pageNumber"].firstMatch.label.hasPrefix("Replaying page"), "the title bar doesn't say it is replaying")
        if isPad {
            // Every speed at once on the iPad (e2-replay).
            let speeds = app.descendants(matching: .any)["replay.speeds"].firstMatch
            XCTAssertTrue(speeds.exists, "no speeds on the iPad")
            speeds.buttons["2×"].firstMatch.tap()
            XCTAssertTrue(speeds.buttons["2×"].firstMatch.isSelected, "2× is not chosen")
        } else {
            let speed = app.buttons["replay.speed"].firstMatch
            XCTAssertGreaterThanOrEqual(min(speed.frame.width, speed.frame.height), 44 - 0.01, "the speed is \(speed.frame.size)")
            XCTAssertEqual(speed.value as? String, "1×")
            speed.tap()
            XCTAssertEqual(speed.value as? String, "2×")
        }
        let play = app.buttons["replay.play"]
        let before = play.label
        play.tap()
        XCTAssertNotEqual(play.label, before, "Play/Pause did not switch")
        XCTAssertTrue(app.staticTexts["Replay paused"].firstMatch.waitForExistence(timeout: 2) || before == "Play",
                      "the title bar doesn't say the replay is paused")
        close.tap()
        XCTAssertFalse(close.waitForExistence(timeout: 2), "Stop replay did not end the replay")
    }

    /// #278, `e2-more`: More › Open side by side (iPad) opens the chooser for what goes beside the notebook.
    @MainActor
    func testOpenSideBySideFromMore() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("side by side needs the iPad") }
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10))
        notebook.tap()
        XCTAssertTrue(app.staticTexts["editor.pageNumber"].firstMatch.waitForExistence(timeout: 10))
        app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch.tap()
        let row = app.buttons["editor.sideBySide"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "no Open side by side in More")
        XCTAssertGreaterThan(row.frame.minY, app.buttons["editor.focus"].firstMatch.frame.minY - 1, "not after Focus mode")
        row.tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5)
                      || app.textFields.firstMatch.waitForExistence(timeout: 1), "the chooser did not open")
    }

    /// PAG-08: a deleted page waits under Deleted pages at the end of the
    /// Pages panel, and Restore puts it back in its place (#274).
    @MainActor
    func testDeletedPagesRestoreAPage() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("the Pages panel is on iPad") }
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10))
        notebook.tap()
        let pageNumber = app.staticTexts["editor.pageNumber"].firstMatch
        XCTAssertTrue(pageNumber.waitForExistence(timeout: 10))
        let count = pageCount(pageNumber.label)
        XCTAssertGreaterThan(count, 1, "the sample needs two pages")

        let more = app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch
        more.tap()
        let delete = app.buttons["editor.deletePage"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in self.pageCount(pageNumber.label) == count - 1 }, object: nil)], timeout: 5),
            .completed, "the page was not deleted")

        if !app.buttons["pages.page.1"].firstMatch.exists { app.buttons["editor.pages"].firstMatch.tap() }
        let row = app.buttons["pages.deleted"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "no Deleted pages in the Pages panel")
        XCTAssertGreaterThanOrEqual(row.frame.height, 44)
        row.tap()
        let restore = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pages.deleted.restore.'")).firstMatch
        XCTAssertTrue(restore.waitForExistence(timeout: 5), "no Restore in Deleted pages")
        XCTAssertTrue(app.staticTexts["30 days left"].firstMatch.exists, "the days left are missing")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "deleted-pages"
        shot.lifetime = .keepAlways
        add(shot)
        restore.tap()
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in self.pageCount(pageNumber.label) == count }, object: nil)], timeout: 5),
            .completed, "Restore did not bring the page back")
        XCTAssertFalse(row.waitForExistence(timeout: 2), "Deleted pages is still shown with nothing in it")
    }

    /// Flow 2: Notebook info in the title bar, and the pen box with its
    /// opacity, the color wheel and the trash for the chosen saved pen.
    @MainActor
    func testNotebookInfoAndThePenBox() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("the title bar's info is on iPad") }
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10))
        notebook.tap()

        // Info is in More (Ali, 2026-11-26), not on the title bar.
        XCTAssertFalse(app.buttons["editor.info"].exists, "Notebook info is still on the title bar")
        XCTAssertFalse(app.buttons["editor.findBar"].exists, "Find is still on the title bar")
        let more = app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "no More in the title bar")
        more.tap()
        let info = app.buttons["editor.more.info"].firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: 5), "no Info in More")
        info.tap()
        // Draw with finger comes before Undo (e2-write).
        let finger = app.buttons["editor.fingerDrawing"].firstMatch, undo = app.buttons["editor.undo"].firstMatch
        if finger.exists, undo.exists {
            XCTAssertLessThan(finger.frame.maxX, undo.frame.minX + 1, "Draw with finger is not before Undo")
        }
        let panel = app.descendants(matching: .any).matching(identifier: "notebookInfo").firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 5), "the info panel did not open")
        XCTAssertTrue(app.staticTexts["Pages, 4"].exists || app.staticTexts["Pages"].exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()

        app.buttons["tool.penBox"].firstMatch.tap()
        XCTAssertTrue(app.sliders["penBox.opacity"].firstMatch.waitForExistence(timeout: 5), "no opacity in the pen box")
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "penBox.wheel").firstMatch.exists, "no color wheel")
        XCTAssertTrue(app.buttons["penBox.delete"].firstMatch.exists, "no trash for the chosen pen")
    }

    /// "Page 2 of 3" -> 3
    private func pageCount(_ label: String) -> Int {
        Int(label.split(separator: " ").last ?? "") ?? 0
    }

    /// The canvas reports "1 stroke" or "N strokes" as its accessibility value.
    private func strokes(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        return Int(value.split(separator: " ").first ?? "") ?? -1
    }

    private func wait(for canvas: XCUIElement, strokes expected: Int) -> Bool {
        let predicate = NSPredicate { _, _ in self.strokes(canvas) == expected }
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: nil)
        return XCTWaiter().wait(for: [expectation], timeout: 5) == .completed
    }
}
