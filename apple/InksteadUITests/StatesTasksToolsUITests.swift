// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Empty, error and offline states of flows 9 to 13 (docs/release/states.md; ready-for-1.0 section 5): tasks,
/// scanning, onboarding, ink tools and live math, and the other screens. A state a simulator can't reach (no
/// notifications, no iCloud, recognition that fails, an export that fails, no connection) is forced with the
/// debug-only launch argument `-test.state <name>` (`STLTestState`).
///
/// English. The tablet layout (iPad, the open Duo) through the sidebar, the iPhone through its tabs; the editor's
/// ink tools are checked on the iPad, as FormulaUITests and LiveMathUITests do.
final class StatesTasksToolsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    // MARK: Flow 9, Tasks

    /// `tasks-filtered-none`: a filter that matches nothing says so and offers Clear filters.
    @MainActor
    func testAFilterThatMatchesNothingOffersClearFilters() throws {
        let app = launch()
        open(app, sidebar: "tasks", tab: "Tasks")
        assertShows(app, "Nothing left to do")
        tap(app.buttons["tasks.filter.sources"], "no Sources chip")
        let markdown = app.buttons["tasks.filter.option.markdown"].firstMatch
        XCTAssertTrue(markdown.waitForExistence(timeout: 5), "sources menu not shown")
        markdown.tap()
        closeMenu(app, while: markdown, chip: "tasks.filter.sources")
        assertShows(app, "No open tasks match")
        tap(app.buttons["tasks.clearFilters"], "no Clear filters")
        assertShows(app, "Nothing left to do")
    }

    /// Notify A3: with notifications off, Tasks says reminders won't ring and opens Settings.
    @MainActor
    func testNotificationsOffSayRemindersWillNotRing() throws {
        let app = launch(state: "notificationsOff")
        open(app, sidebar: "tasks", tab: "Tasks")
        XCTAssertTrue(app.descendants(matching: .any)["tasks.notificationsOff"].firstMatch.waitForExistence(timeout: 10),
                      "no notifications-off banner")
        XCTAssertTrue(app.buttons["tasks.notificationsOff.settings"].firstMatch.exists, "no Open Settings")
        assertShows(app, "Notifications are off for Inkstead")
    }

    /// `today-empty`: a day with nothing due says so, under the ways to capture.
    @MainActor
    func testTodayWithNothingSaysSo() throws {
        let app = launch()
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            tap(SidebarList.row(app, "sidebar.knowledge.today"), "no Today in the sidebar")
        } else {
            PhoneTabs.tab(app, "Today").tap()
        }
        assertShows(app, "Nothing due today.")
        assertShows(app, "Today's note")
    }

    /// `todotxt-error`: a line whose date isn't a day is said above the list and shown exactly as it is.
    @MainActor
    func testATodoLineThatCantBeReadIsKeptAsItIs() throws {
        let app = launch()
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            tap(SidebarList.row(app, "sidebar.knowledge.todo"), "no todo.txt in the sidebar")
        } else {
            PhoneTabs.tab(app, "Tasks").tap()
            tap(app.navigationBars.buttons["More"], "no More on the Tasks tab")
            tap(app.buttons["todo.txt"], "no todo.txt under More")
        }
        let field = app.textFields.matching(NSPredicate(format: "label == %@ OR placeholderValue BEGINSWITH %@",
                                                        "Add task", "Add a task")).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "no Add task field")
        field.tap()
        field.typeText("(B) Order more graph paper due:2026-13-02\n")
        XCTAssertTrue(app.descendants(matching: .any)["todo.unreadable"].firstMatch.waitForExistence(timeout: 10),
                      "no banner for the line that can't be read")
        let line = app.descendants(matching: .any)["todo.line.unreadable"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 5), "the line is not listed as it is")
        XCTAssertTrue(line.label.contains("due:2026-13-02"), line.label)
    }

    /// Correct for a handwritten task whose words aren't known yet: says why, and Save waits.
    @MainActor
    func testCorrectWithNothingToCorrectSaysWhy() throws {
        let app = launch(["-demo.coreGaps"], state: "correctNone")
        open(app, sidebar: "tasks", tab: "Tasks")
        let noDate = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "No date")).firstMatch
        XCTAssertTrue(noDate.waitForExistence(timeout: 15), "No date group not shown")
        noDate.staticTexts["No date"].firstMatch.tap()
        tap(app.descendants(matching: .any)["tasks.ink"], "the handwritten task is not listed")
        tap(app.buttons["tasks.panel.correct"], "no Correct under Read as")
        XCTAssertTrue(app.descendants(matching: .any)["tasks.correct.none"].firstMatch.waitForExistence(timeout: 10),
                      "no line saying there is nothing to correct")
        XCTAssertFalse(app.buttons["tasks.correct.save"].firstMatch.isEnabled, "Save with nothing to save")
    }

    // MARK: Flow 10, Scanning

    /// The last page deleted in Review scan: no pages yet, and the way on.
    @MainActor
    func testDeletingEveryPageLeavesNoPagesYet() throws {
        let app = launch(["-scan.samples"])
        newScan(app)
        XCTAssertTrue(app.buttons["scan.save"].firstMatch.waitForExistence(timeout: 20), "Review scan not shown")
        let delete = app.buttons["scan.delete"].firstMatch
        let empty = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "No pages yet")).firstMatch
        for _ in 0..<4 where !empty.exists {
            XCTAssertTrue(delete.waitForExistence(timeout: 5), "no Delete in Review scan")
            delete.tap()
            _ = empty.waitForExistence(timeout: 2)
        }
        XCTAssertTrue(empty.waitForExistence(timeout: 5), "‘No pages yet’ is not shown")
    }

    /// `scan-ocr-error`: recognition that fails says which pages, and the scan stays saved.
    @MainActor
    func testRecognitionThatFailsSaysWhichPages() throws {
        let app = launch(["-scan.samples"], state: "scanOCRFails")
        newScan(app)
        tap(app.buttons["scan.save"], "Review scan not shown", timeout: 20)
        tap(app.buttons["scan.save.go"], "save sheet not shown")
        XCTAssertTrue(app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20), "PDF not opened")
        assertShows(app, "couldn't be read. The other pages can be searched now.", timeout: 60)
    }

    /// `save-error`: Save scan that can't save says why, in the sheet, and the sheet stays.
    @MainActor
    func testSavingAScanThatCantBeSavedSaysWhy() throws {
        let app = launch(["-scan.samples"])
        newScan(app)
        tap(app.buttons["scan.save"], "Review scan not shown", timeout: 20)
        let name = app.textFields["scan.save.name"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5), "no Name field")
        name.tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 80))
        app.buttons["scan.save.go"].firstMatch.tap()
        let error = app.descendants(matching: .any)["scan.save.error"].firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 5), "no line saying why it can't be saved")
        XCTAssertTrue(error.label.contains("Give the scan a name first"), error.label)
        XCTAssertTrue(app.buttons["scan.save.go"].firstMatch.exists, "the save sheet closed")
    }

    // MARK: Flow 11, Onboarding

    /// Library A4: a library folder without access says what happened and how to give it.
    @MainActor
    func testAFolderThatCantBeOpenedSaysHowToGiveAccess() throws {
        let app = launch(state: "folderDenied")
        openSettingsGroup(app, "settings.group.general")
        let location = app.buttons["settings.location"].firstMatch
        scrollTo(location, in: app)
        tap(location, "no Library location in General")
        XCTAssertTrue(app.descendants(matching: .any)["location.denied"].firstMatch.waitForExistence(timeout: 10),
                      "no card for the folder that can't be opened")
        XCTAssertTrue(app.buttons["location.pickAgain"].firstMatch.exists, "no Choose the folder again")
        assertShows(app, "Access to the folder wasn’t given. Nothing was changed.")
    }

    /// `where-icloud-off`: a folder you choose, with iCloud Drive off: the warning, and the other places stay.
    @MainActor
    func testICloudDriveOffKeepsTheOtherPlaces() throws {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(firstRunDone: false)
            + ["-ui.onboarding.completed", "NO", "-pen.writingHand", "", "-test.state", "icloudOff"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        tap(app.buttons["onboarding.start"], "the welcome did not show", timeout: 15)
        tap(app.buttons["onboarding.folder"], "no In a folder you choose")
        XCTAssertTrue(app.descendants(matching: .any)["onboarding.icloudOff"].firstMatch.waitForExistence(timeout: 5),
                      "no iCloud Drive warning")
        XCTAssertTrue(app.buttons["onboarding.device"].firstMatch.exists, "On this device went")
        XCTAssertTrue(app.buttons["onboarding.pair"].firstMatch.exists, "From another device went")
        XCTAssertTrue(app.buttons["onboarding.next"].firstMatch.isEnabled, "Continue waits")
    }

    // MARK: Flow 12, Ink tools and live math

    /// Live math that finds a sum it can't read says to write it larger (once a page).
    @MainActor
    func testASumThatCantBeReadSaysToWriteItLarger() throws {
        let app = try openLiveMath(state: "liveMathUnread")
        assertShows(app, "Couldn't read the sum. Write it a bit larger.", timeout: 60)
    }

    /// `f12-math-reading`: a reading that takes a moment says so, and the line goes when it is done.
    @MainActor
    func testLiveMathSaysItIsStillReading() throws {
        let app = try openLiveMath(state: "liveMathSlow")
        let reading = app.descendants(matching: .any)["livemath.reading"].firstMatch
        XCTAssertTrue(reading.waitForExistence(timeout: 30), "no reading line while the page is read")
        XCTAssertTrue(reading.label.contains("Reading"), reading.label)
        XCTAssertTrue(reading.waitForNonExistence(timeout: 20), "the reading line stayed")
    }

    /// `f12-recognize-fallback`: handwriting that can't be read as a formula says so, with the field to type in.
    @MainActor
    func testAFormulaThatCantBeReadOffersTyping() throws {
        let (app, canvas) = try openNotebook(["-canvas.lassoMode", "rectangle"], state: "formulaUnread")
        lassoAndMath(app, canvas)
        XCTAssertTrue(app.descendants(matching: .any)["math.readFailed"].firstMatch.waitForExistence(timeout: 15),
                      "no line saying the formula can't be read")
        assertShows(app, "Inkstead could not read a formula here. Type it instead.")
    }

    /// `f12-mathsheet-error`: a formula that can't be rendered says why, and Insert waits.
    @MainActor
    func testAFormulaThatCantBeRenderedSaysWhy() throws {
        let (app, _) = try openNotebook()
        openMoreTile(app, "insert.formula")
        let field = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND (elementType == %d OR elementType == %d)", "math.formula",
            XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue
        )).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "the math sheet did not open")
        field.tap()
        field.typeText("\\frac{1}{")
        let error = app.descendants(matching: .any)["math.parseError"].firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 5), "no reason why the formula can't be rendered")
        XCTAssertFalse(error.label.isEmpty)
        XCTAssertFalse(app.buttons["math.insert"].firstMatch.isEnabled, "Insert while the formula can't be rendered")
    }

    /// `f12-graph-error`: a new graph with nothing to plot says what to type.
    @MainActor
    func testAGraphWithNothingToPlotSaysWhatToType() throws {
        let (app, _) = try openNotebook()
        openMoreTile(app, "insert.graph")
        let nothing = app.descendants(matching: .any)["graph.nothing"].firstMatch
        XCTAssertTrue(nothing.waitForExistence(timeout: 10), "no line saying there is nothing to plot")
        XCTAssertTrue(nothing.label.contains("Nothing to plot yet"), nothing.label)
    }

    // MARK: Flow 13, Other

    /// `version-history-empty`: a notebook without saved versions says when they are made.
    @MainActor
    func testVersionHistoryOfANewNotebookIsEmpty() throws {
        let app = launch()
        _ = PhoneLibrary.openNotebook(app)
        openHistory(app)
        XCTAssertTrue(app.descendants(matching: .any)["history.empty"].firstMatch.waitForExistence(timeout: 15),
                      "no empty version history")
        assertShows(app, "No versions yet")
    }

    /// `version-history-loading`: while the versions load the sheet says so, then shows what it found.
    @MainActor
    func testVersionHistorySaysItIsLoading() throws {
        let app = launch(state: "historySlow")
        _ = PhoneLibrary.openNotebook(app)
        openHistory(app)
        let loading = app.descendants(matching: .any)["history.loading"].firstMatch
        XCTAssertTrue(loading.waitForExistence(timeout: 10), "no loading line")
        XCTAssertTrue(loading.label.contains("Loading versions"), loading.label)
        XCTAssertTrue(app.descendants(matching: .any)["history.empty"].firstMatch.waitForExistence(timeout: 15),
                      "the versions never showed")
        XCTAssertFalse(loading.exists, "the loading line stayed")
    }

    /// `export-progress`: Export the whole library shows its progress with Cancel, then why it failed.
    @MainActor
    func testAnExportShowsProgressThenWhyItFailed() throws {
        let app = launch(state: "exportFails")
        openSettingsGroup(app, "settings.group.backup")
        let export = app.descendants(matching: .any)["backup.export"].firstMatch
        scrollTo(export, in: app)
        tap(export, "no Export the whole library")
        XCTAssertTrue(app.descendants(matching: .any)["exchange.progress"].firstMatch.waitForExistence(timeout: 5),
                      "no progress while exporting")
        XCTAssertTrue(app.buttons["exchange.cancel"].firstMatch.exists, "no Cancel on the export")
        assertShows(app, "Something went wrong", timeout: 15)
    }

    /// `share-menu-offline`: sharing the library without a connection says inviting waits for one.
    @MainActor
    func testSharingOfflineSaysInvitingWaits() throws {
        let app = launch(state: "shareOffline")
        try XCTSkipUnless(PhoneLibrary.usesTabletShell(app), "the libraries menu is in the tablet layout's sidebar")
        LibraryTestSteps.showSidebar(app)
        tap(SidebarList.row(app, "sidebar.libraries"), "no libraries menu in the sidebar")
        tap(app.buttons["libraries.share"], "no Share library in the libraries menu")
        XCTAssertTrue(app.descendants(matching: .any)["collab.offline"].firstMatch.waitForExistence(timeout: 10),
                      "no offline line in Share library")
        assertShows(app, "Inviting people waits for a connection.")
    }

    // MARK: Steps

    @MainActor
    private func launch(_ extra: [String] = [], state: String? = nil) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += extra + UITestLaunch.fresh(language: "en")
        if let state { app.launchArguments += ["-test.state", state] }
        UITestLaunch.silenceLogs(app)
        app.launch()
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 15) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "the library did not show")
        return app
    }

    /// A place: its sidebar row in the tablet layout, its tab on an iPhone.
    @MainActor
    private func open(_ app: XCUIApplication, sidebar: String, tab: String) {
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            tap(SidebarList.row(app, "sidebar.\(sidebar)"), "no \(sidebar) in the sidebar")
        } else {
            PhoneTabs.tab(app, tab).tap()
        }
    }

    /// Closes a chip's popover: a tap beside it, then Escape, then the chip itself (as TasksUITests does).
    @MainActor
    private func closeMenu(_ app: XCUIApplication, while option: XCUIElement, chip: String) {
        let closed = NSPredicate(format: "exists == false")
        func menuCloses(_ seconds: TimeInterval) -> Bool {
            XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: closed, object: option)], timeout: seconds) == .completed
        }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.95)).tap()
        if !menuCloses(2) { app.typeKey(XCUIKeyboardKey.escape, modifierFlags: []) }
        if !menuCloses(2) { app.buttons[chip].firstMatch.tap() }
        XCTAssertTrue(menuCloses(3), "the menu did not close")
    }

    /// New › More › Scan document; an iPhone goes to All notes first, where New is.
    @MainActor
    private func newScan(_ app: XCUIApplication) {
        let new = app.buttons["library.new"].firstMatch
        if !PhoneLibrary.usesTabletShell(app), !new.waitForExistence(timeout: 2) {
            PhoneLibrary.showNotes(app)
            app.buttons["notes.allNotes"].firstMatch.tap()
            XCTAssertTrue(new.waitForExistence(timeout: 10), "no New in All notes")
        }
        LibraryTestSteps.newItem(app, "new.scan").tap()
    }

    /// Opens Settings and the group `id`: beside the list on an iPad, pushed on a phone.
    @MainActor
    private func openSettingsGroup(_ app: XCUIApplication, _ id: String) {
        app.buttons["settings.open"].firstMatch.tap()
        let group = app.buttons[id].firstMatch
        for _ in 0..<6 where !(group.exists && group.isHittable) {
            let anchor = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "settings.group.")).firstMatch
            if anchor.exists { anchor.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
            _ = group.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(group.waitForExistence(timeout: 5), "\(id) is not in Settings")
        group.tap()
    }

    /// Scrolls the settings page until `element` can be tapped.
    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            app.swipeUp(velocity: .slow)
            _ = element.waitForExistence(timeout: 1)
        }
    }

    /// The editor's More menu, scrolled to Version history (VersionHistoryUITests).
    @MainActor
    private func openHistory(_ app: XCUIApplication) {
        let more = app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "no More in the editor")
        more.tap()
        let menu = app.descendants(matching: .any).matching(identifier: "editor.moreMenu").firstMatch
        let history = app.buttons["editor.history"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "More did not open")
        var tries = 0
        while !history.isHittable, tries < 8, menu.exists {
            menu.swipeUp(velocity: .slow)
            tries += 1
        }
        XCTAssertTrue(history.isHittable, "no Version history in More")
        history.tap()
    }

    /// The sample notebook open in the iPad editor (FormulaUITests).
    @MainActor
    private func openNotebook(_ extra: [String] = [], state: String? = nil) throws -> (XCUIApplication, XCUIElement) {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always"] + extra + UITestLaunch.fresh(language: "en")
        if let state { app.launchArguments += ["-test.state", state] }
        UITestLaunch.silenceLogs(app)
        app.launch()
        tap(app.buttons["library.notebook"], "no notebook in All notes", timeout: 20)
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 30), "canvas not shown")
        return (app, canvas)
    }

    /// The `-demo.liveMath` notebook open in the iPad editor (LiveMathUITests).
    @MainActor
    private func openLiveMath(state: String) throws -> XCUIApplication {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always", "-demo.liveMath", "-test.state", state]
            + UITestLaunch.fresh(language: "en")
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons.matching(identifier: "library.notebook")
            .matching(NSPredicate(format: "label CONTAINS %@", "Live math")).firstMatch
        tap(notebook, "no Live math notebook in All notes", timeout: 20)
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 30), "canvas not shown")
        return app
    }

    /// An Insert tile: on the iPad's tool bar, or in More tools.
    @MainActor
    private func openMoreTile(_ app: XCUIApplication, _ id: String) {
        var insert = app.buttons[id].firstMatch
        if !insert.waitForExistence(timeout: 3) {
            app.buttons["tool.more"].firstMatch.tap()
            insert = MoreToolsPanel.tile(app, id)
        }
        XCTAssertTrue(insert.waitForExistence(timeout: 5), "no \(id) in More tools")
        insert.tap()
    }

    /// Writes "x + 1" low on the page with a finger, lassoes it and picks Math (FormulaUITests).
    @MainActor
    private func lassoAndMath(_ app: XCUIApplication, _ canvas: XCUIElement) {
        func line(_ from: CGVector, _ to: CGVector) {
            EditorPage.point(canvas, from.dx, from.dy).press(forDuration: 0.05, thenDragTo: EditorPage.point(canvas, to.dx, to.dy))
        }
        line(CGVector(dx: 0.30, dy: 0.72), CGVector(dx: 0.34, dy: 0.77))
        line(CGVector(dx: 0.34, dy: 0.72), CGVector(dx: 0.30, dy: 0.77))
        line(CGVector(dx: 0.38, dy: 0.745), CGVector(dx: 0.42, dy: 0.745))
        line(CGVector(dx: 0.40, dy: 0.72), CGVector(dx: 0.40, dy: 0.77))
        line(CGVector(dx: 0.46, dy: 0.72), CGVector(dx: 0.46, dy: 0.77))
        app.buttons["tool.lasso"].firstMatch.tap()
        line(CGVector(dx: 0.27, dy: 0.70), CGVector(dx: 0.50, dy: 0.80))
        XCTAssertTrue(app.otherElements["selectionBar"].firstMatch.waitForExistence(timeout: 5), "the lasso selected nothing")
        app.buttons["selection.more"].firstMatch.tap()
        let math = app.buttons["selection.more.function"].firstMatch
        if !math.exists { app.otherElements["selection.moreMenu"].firstMatch.swipeUp() }
        XCTAssertTrue(math.waitForExistence(timeout: 5), "no Math in the selection's More")
        math.tap()
    }

    @MainActor
    private func tap(_ element: XCUIElement, _ message: String, timeout: TimeInterval = 10,
                     file: StaticString = #filePath, line: UInt = #line) {
        let target = element.firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: timeout), message, file: file, line: line)
        target.tap()
    }

    /// Some element on screen reads `words` (a state's title or line, in any element type).
    @MainActor
    private func assertShows(_ app: XCUIApplication, _ words: String, timeout: TimeInterval = 10,
                             file: StaticString = #filePath, line: UInt = #line) {
        let element = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "‘\(words)’ is not shown", file: file, line: line)
    }
}
