// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The screens of the core gap round on the iPad: the star in review (flow
/// 6), "Add the Welcome notebook again" (flow 8), a handwritten task's date
/// and "Correct" (flow 9), and in a PDF your own outline, an inserted page
/// and an underline (flow 4). With SCREENSHOT_DIR set, the screens are saved.
final class CoreGapsUITests: XCTestCase {
    private var outputDir: URL?

    override func setUpWithError() throws {
        continueAfterFailure = false
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            outputDir = URL(fileURLWithPath: dir, isDirectory: true)
            try FileManager.default.createDirectory(at: outputDir!, withIntermediateDirectories: true)
        }
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        // The iPad in landscape, its sidebar beside the content; the iPhone has tabs.
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += extra
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")
        return app
    }

    /// Done in Settings. On the iPhone Duo's cover a group's page shows only Back beside the tab bar, with Done on the
    /// list (r23 Duo closed: "Failed to tap settings.done"): Back to the list first.
    @MainActor
    private func closeSettings(_ app: XCUIApplication) {
        let done = app.buttons["settings.done"].firstMatch
        let back = app.buttons["BackButton"].firstMatch
        for _ in 0..<2 where !done.waitForExistence(timeout: 2) && back.exists { back.tap() }
        XCTAssertTrue(done.waitForExistence(timeout: 3), "no Done in Settings")
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5), "Settings stayed open")
    }

    /// Undo or Redo while annotating: the bar's button in the iPad layout, the first rows of More in the iPhone's (P2).
    @MainActor
    private func readerHistory(_ app: XCUIApplication, _ name: String, id: String) {
        let bar = app.buttons[id].firstMatch
        if bar.exists, bar.isHittable {
            bar.tap()
            return
        }
        app.buttons["pdf.more"].firstMatch.tap()
        let item = app.buttons[name].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "no \(name) in More while annotating")
        item.tap()
        XCTAssertTrue(item.waitForNonExistence(timeout: 3), "More stayed open after \(name)")
    }

    @MainActor
    private func openSidebar(_ id: String, _ app: XCUIApplication) {
        // The iPhone has no sidebar: Study and Tasks are tabs there (r16 iPhone: "sidebar.tasks not in the sidebar").
        if !PhoneLibrary.usesTabletShell(app), let tab = ["sidebar.study": "Study", "sidebar.tasks": "Tasks"][id] {
            let button = PhoneTabs.tab(app, tab)
            XCTAssertTrue(button.waitForExistence(timeout: 5), "\(tab) not in the tab bar")
            button.tap()
            return
        }
        let item = SidebarList.row(app, id)
        XCTAssertTrue(item.waitForExistence(timeout: 5), "\(id) not in the sidebar")
        item.tap()
    }

    /// Flow 6, Review A1: the star in the card's corner.
    @MainActor
    func testStarACardInReview() throws {
        let app = launch(["-demo.seed"])
        openSidebar("sidebar.study", app)
        let start = app.buttons["study.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10), "study overview not shown")
        start.tap()
        let star = app.buttons["study.star"].firstMatch
        XCTAssertTrue(star.waitForExistence(timeout: 10), "no star on the card")
        XCTAssertFalse(star.isSelected)
        star.tap()
        XCTAssertTrue(star.waitForSelection(true), "the star did not go on")
        shot("study-starred", app)
        star.tap()
        XCTAssertTrue(star.waitForSelection(false), "the star did not come off")
    }

    /// Flow 8: Settings › General › "Add the Welcome notebook again".
    @MainActor
    func testAddTheWelcomeNotebookAgain() throws {
        let app = launch()
        // On an iPhone the app starts on the Notes home, which lists places: the notebooks are counted in All notes
        // afterwards (r18b iPhone: "the notebook is not in the library").
        let phone = !PhoneLibrary.usesTabletShell(app)
        let tiles = app.buttons.matching(identifier: "library.notebook")
        let before = phone ? 0 : tiles.count
        app.buttons["settings.open"].firstMatch.tap()
        let general = app.buttons["settings.group.general"].firstMatch
        if general.waitForExistence(timeout: 5) { general.tap() }
        // The row by its identifier, or by its name where the Form row carries the button (InkTapArea in a List).
        let add = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label BEGINSWITH %@",
                                                   "settings.welcomeNotebook", "Add the Welcome notebook again")).firstMatch
        // Swipe the General list itself: on an iPad Settings has two columns, and the app's middle is not the list.
        // The list makes a row only when it scrolls into view.
        let generalList = app.collectionViews.containing(NSPredicate(format: "identifier == %@", "settings.language")).firstMatch
        for _ in 0..<6 where !(add.exists && add.isHittable) {
            let list: XCUIElement = generalList.exists ? generalList : app
            list.swipeUp()
        }
        XCTAssertTrue(add.waitForExistence(timeout: 5), "no Add the Welcome notebook again")
        XCTAssertTrue(add.isEnabled)
        shot("settings-welcome-notebook", app)
        add.tap()
        let notice = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "is in your library")).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 10), "no notice")
        closeSettings(app)
        if phone { LibraryTestSteps.showAllNotes(app) }
        let copy = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                                                    "library.notebook", "Welcome to Inkstead")).firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 10), "the notebook is not in the library")
        XCTAssertGreaterThan(tiles.count, before, "the library does not show the new notebook")
        shot("library-welcome-again", app)
    }

    /// Flow 9: a handwritten task's date in the picker, and "Correct".
    @MainActor
    func testDateAndCorrectAHandwrittenTask() throws {
        let app = launch(["-demo.coreGaps"])
        openSidebar("sidebar.tasks", app)
        let noDate = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "No date")).firstMatch
        XCTAssertTrue(noDate.waitForExistence(timeout: 15), "No date group not shown")
        noDate.staticTexts["No date"].firstMatch.tap()
        let ink = app.descendants(matching: .any)["tasks.ink"].firstMatch
        XCTAssertTrue(ink.waitForExistence(timeout: 10), "the handwritten task is not listed")
        ink.tap()

        // The panel: Date works for a handwritten task now.
        let date = app.buttons["tasks.panel.date"].firstMatch
        XCTAssertTrue(date.waitForExistence(timeout: 5), "no Date for a handwritten task")
        let correct = app.buttons["tasks.panel.correct"].firstMatch
        XCTAssertTrue(correct.waitForExistence(timeout: 5), "no Correct under Read as")
        shot("tasks-handwritten-panel", app)
        date.tap()
        let today = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Today,")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 5), "picker not shown")
        shot("tasks-handwritten-picker", app)
        today.tap()
        app.buttons["tasks.picker.done"].firstMatch.tap()
        let todayGroup = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Today")).firstMatch
        XCTAssertTrue(todayGroup.waitForExistence(timeout: 10), "the task is not due today")

        // Correct: the word typed again is read as it.
        XCTAssertTrue(correct.waitForExistence(timeout: 5))
        correct.tap()
        let field = app.textFields["tasks.correct.field.0"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "no word to correct")
        field.tap()
        field.press(forDuration: 1.0)
        if app.menuItems["Select All"].firstMatch.waitForExistence(timeout: 2) {
            app.menuItems["Select All"].firstMatch.tap()
        }
        field.typeText("Swing")
        shot("tasks-correct", app)
        app.buttons["tasks.correct.save"].firstMatch.tap()
        let readAs = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Swing")).firstMatch
        XCTAssertTrue(readAs.waitForExistence(timeout: 10), "the corrected text is not shown")
        shot("tasks-corrected", app)
    }

    /// Flow 4: your own outline, an inserted page written on, and an
    /// underline switched to a strikethrough.
    @MainActor
    func testOutlineInsertedPageAndUnderlineInAPDF() throws {
        let app = launch(["-demo.coreGaps"])
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: "Mechanics"), "the PDF is not in the library")
        let opened = app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20)
        if !opened, app.descendants(matching: .any)["pdf.damaged"].exists {
            // A build without Frameworks/PDFium.xcframework can't open any PDF.
            XCTFail("PDFium missing: this build has no PDF engine (apple/scripts/fetch-pdfium.sh, then generate.sh)")
            return
        }
        XCTAssertTrue(opened, "PDF not opened")
        sleep(1)

        // Underline: a long press selects a line, then More › Underline (P4); Strikethrough is only in the editor.
        let pages = app.descendants(matching: .any)["pdf.pages"].firstMatch
        pages.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.2)).press(forDuration: 1.0)
        let more = app.buttons["pdf.selection.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "no More in the selection menu")
        XCTAssertFalse(app.buttons["pdf.mark.strikethrough"].firstMatch.exists, "Strikethrough is on the selection menu")
        shot("pdf-selection-menu", app)
        more.tap()
        let underline = app.buttons["pdf.mark.underline"].firstMatch
        XCTAssertTrue(underline.waitForExistence(timeout: 5), "no Underline in the selection's More")
        underline.tap()
        XCTAssertFalse(app.descendants(matching: .any)["pdf.selectionBar"].firstMatch.waitForExistence(timeout: 2))
        shot("pdf-underlined", app)

        // Mark A2: Underline opened the editor; the underline becomes a strikethrough there.
        let kind = app.otherElements["pdf.highlight.kind"].firstMatch
        XCTAssertTrue(kind.waitForExistence(timeout: 5), "no Highlight, Underline, Strike in the mark's menu")
        XCTAssertTrue(kind.buttons["Underline"].isSelected, "the mark is not an underline")
        kind.buttons["Strike"].tap()
        XCTAssertTrue(kind.buttons["Strike"].waitForSelection(true), "the mark did not become a strikethrough")
        shot("pdf-mark-kind", app)
        app.buttons["Done"].firstMatch.tap()
        XCTAssertFalse(kind.waitForExistence(timeout: 2))

        // Insert page after: from the strip, then delete it.
        let tablet = PhoneLibrary.usesTabletShell(app)
        if tablet {
            let insert = app.buttons["pdf.insertPage"].firstMatch
            if !insert.waitForExistence(timeout: 3) { app.buttons["pdf.sidebar"].firstMatch.tap() }
            XCTAssertTrue(insert.waitForExistence(timeout: 5), "no Insert a page after this one")
            insert.tap()
        } else {
            // The iPhone has no page strip: Insert page after is in the page's own menu, its chevron in Pages
            // (decision 29 B; r20b iPhone: "no Insert a page after this one").
            app.buttons["pdf.sidebar"].firstMatch.tap()
            let pagesTab = app.buttons["pdf.sidebar.pages"].firstMatch
            XCTAssertTrue(pagesTab.waitForExistence(timeout: 5), "no Pages tab")
            pagesTab.tap()
            let chevron = app.buttons["pdf.pages.menu"].firstMatch
            XCTAssertTrue(chevron.waitForExistence(timeout: 5), "no page menu")
            chevron.tap()
            let insertAfter = app.buttons["Insert page after"].firstMatch
            XCTAssertTrue(insertAfter.waitForExistence(timeout: 5), "no Insert page after in the page menu")
            insertAfter.tap()
        }
        let caption = app.descendants(matching: .any)["pdf.inserted.caption"].firstMatch
        if !tablet {
            // The panel covers the page on an iPhone: Done closes it, whether or not the caption is already in the
            // tree under it (r22 iPhone: the panel stayed, so More was out of reach, "no Draw with finger").
            let done = app.buttons["Done"].firstMatch
            if done.waitForExistence(timeout: 3) { done.tap() }
            XCTAssertTrue(app.buttons["pdf.sidebar.pages"].firstMatch.waitForNonExistence(timeout: 5), "the Pages panel stayed open")
        }
        XCTAssertTrue(caption.waitForExistence(timeout: 5), "the inserted page is not shown")
        if tablet { XCTAssertTrue(app.buttons["pdf.inserted.tile"].firstMatch.exists, "the strip does not list it") }
        shot("pdf-inserted-page", app)

        // Writing on it with the reader's pen (a finger, as on the simulator).
        app.buttons["pdf.more"].firstMatch.tap()
        let finger = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Draw with finger")).firstMatch
        XCTAssertTrue(finger.waitForExistence(timeout: 5), "no Draw with finger")
        finger.tap()
        // The menu closes, and Annotate is on, before the finger writes: a tap that only closed the menu left the
        // reader in select, so the stroke went nowhere (iPad).
        let annotate = app.buttons["pdf.annotate"].firstMatch
        XCTAssertTrue(finger.waitForNonExistence(timeout: 3), "the More menu stayed open after Draw with finger")
        // P2: Undo and Redo are in the bar only while Annotate is on.
        XCTAssertFalse(app.buttons["pdf.undo"].firstMatch.exists, "Undo shows while reading")
        annotate.tap()
        XCTAssertTrue(annotate.waitForSelection(true), "Annotate did not turn on")
        // In the bar in the iPad layout; first in More in the iPhone's (P2, r23 iPhone: "no Undo while annotating").
        // There the taps below go through More, which is the check.
        if app.windows.firstMatch.frame.width >= 560 {
            XCTAssertTrue(app.buttons["pdf.undo"].firstMatch.waitForExistence(timeout: 3), "no Undo while annotating")
        }
        let paper = app.descendants(matching: .any)["pdf.inserted.page"].firstMatch
        XCTAssertTrue(paper.waitForExistence(timeout: 5))
        paper.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3))
            .press(forDuration: 0.1, thenDragTo: paper.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.35)))
        XCTAssertEqual(paper.value as? String, "Ink strokes: 1", "the stroke is not on the inserted page")
        shot("pdf-inserted-page-ink", app)
        readerHistory(app, "Undo", id: "pdf.undo")
        XCTAssertNotEqual(paper.value as? String, "Ink strokes: 1", "undo did not take the stroke off")
        readerHistory(app, "Redo", id: "pdf.redo")
        XCTAssertEqual(paper.value as? String, "Ink strokes: 1", "redo did not bring the stroke back")
        app.buttons["pdf.annotate"].firstMatch.tap()
        app.buttons["pdf.inserted.delete"].firstMatch.tap()
        // The alert's own button: tapped from outside the alert, XCUITest's interruption handler took the alert
        // first and chose Cancel (r16 iPad: "the inserted page is still shown").
        let confirm = app.alerts.firstMatch.buttons["Delete page"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "no Delete page in the alert")
        confirm.tap()
        XCTAssertFalse(caption.waitForExistence(timeout: 3), "the inserted page is still shown")

        // Your outline: Add this page in the contents.
        app.buttons["pdf.sidebar"].firstMatch.tap()
        let contents = app.buttons["pdf.sidebar.contents"].firstMatch
        if contents.waitForExistence(timeout: 5) { contents.tap() }
        let addOutline = app.buttons["pdf.ownOutline.add"].firstMatch
        XCTAssertTrue(addOutline.waitForExistence(timeout: 5), "no Your outline")
        addOutline.tap()
        let save = app.buttons["Save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5), "no title to give")
        save.tap()
        XCTAssertTrue(app.buttons["pdf.ownOutline.entry"].firstMatch.waitForExistence(timeout: 5), "the entry is not listed")
        shot("pdf-your-outline", app)

        // The underline is among the notes.
        app.buttons["pdf.sidebar.notes"].firstMatch.tap()
        sleep(1)
        XCTAssertFalse(app.descendants(matching: .any)["pdf.notes.none"].firstMatch.exists, "the underline is not among the notes")
        shot("pdf-notes", app)
    }

    @MainActor
    private func shot(_ name: String, _ app: XCUIApplication) {
        guard let outputDir else { return }
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "ipad-en-light-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
        try? shot.pngRepresentation.write(to: outputDir.appendingPathComponent("ipad-en-light-\(name).png"))
    }
}

private extension XCUIElement {
    /// Waits until the element is (or is not) selected.
    func waitForSelection(_ selected: Bool, timeout: TimeInterval = 5) -> Bool {
        let predicate = NSPredicate(format: "isSelected == %@", NSNumber(value: selected))
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: self)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }
}
