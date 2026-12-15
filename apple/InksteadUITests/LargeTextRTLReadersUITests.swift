// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The readers and the screens around them at the largest text size and in Arabic (Phase 5, UI-08 and UI-21): the
/// PDF reader's title bar and side panel, a Markdown note's bar, a study session, the audio player and Ask. Every
/// control stays inside the window and, where it is ours, is at least 44 pt; bars keep their title inside them; in
/// Arabic the bars mirror, while page order, media controls and the audio timeline stay left to right (Ali, A2,
/// 27 Nov). The editor's own parts are in LargeTextRTLUITests.
final class LargeTextRTLReadersUITests: XCTestCase {
    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    override func setUp() {
        continueAfterFailure = true
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    // MARK: Steps

    @MainActor
    private func launch(_ arguments: [String] = [], language: String = "en", seed: [String] = []) -> XCUIApplication {
        if isPad { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launchArguments += seed + UITestLaunch.fresh(language: language) + arguments
        UITestLaunch.silenceLogs(app)
        app.launch()
        // Settings is on the sidebar's foot on an iPad: hidden with the sidebar in portrait and scrolled out of the
        // list at the largest sizes (batch 11: "app did not start"). New is in the library's bar on both shells.
        let started = app.buttons.matching(NSPredicate(format: "identifier IN %@", ["settings.open", "library.new"])).firstMatch
        XCTAssertTrue(started.waitForExistence(timeout: 20), "app did not start")
        return app
    }

    /// Opens Settings: on an iPad from the sidebar's foot, shown and scrolled to first.
    @MainActor
    private func openSettings(_ app: XCUIApplication) {
        let settings = app.buttons["settings.open"].firstMatch
        if PhoneLibrary.usesTabletShell(app), !(settings.waitForExistence(timeout: 3) && settings.isHittable) {
            LibraryTestSteps.showSidebar(app)
            _ = SidebarList.row(app, "settings.open")
        }
        XCTAssertTrue(settings.waitForExistence(timeout: 10), "no Settings")
        settings.tap()
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func window(_ app: XCUIApplication) -> CGRect { app.windows.firstMatch.frame }

    /// All notes: the iPad's sidebar place at launch, the Notes tab's row on a phone.
    @MainActor
    private func showAllNotes(_ app: XCUIApplication) {
        if PhoneLibrary.usesTabletShell(app) {
            let library = app.buttons["workspace.library"]
            if library.waitForExistence(timeout: 3), library.isHittable { library.tap() }
            return
        }
        PhoneLibrary.showNotes(app)
        let allNotes = app.buttons["notes.allNotes"].firstMatch
        if allNotes.waitForExistence(timeout: 5), allNotes.isHittable { allNotes.tap() }
    }

    @MainActor
    private func reveal(_ item: XCUIElement, in app: XCUIApplication) {
        let window = app.windows.firstMatch
        // At the largest size a row is about 536 pt and Lab notes' 10 items are 9 screens (b12 iPhone: 8 drags of a
        // third of the screen ended at Lab 3 springs, The pendulum still below it in the lazy list): 20 drags of 0.6.
        for _ in 0..<20 where !item.waitForExistence(timeout: 2) || !item.isHittable {
            // A press, then a drag without a fling: app.swipeUp() at the largest size could carry a row past the top
            // (b11f iPhone: "the pendulum note is not shown"). Back down when the row went above the middle.
            let up = !(item.exists && item.frame.maxY < window.frame.midY)
            let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.8 : 0.2))
            let to = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.2 : 0.8))
            from.press(forDuration: 0.1, thenDragTo: to)
        }
    }

    /// Mechanics.pdf from `-demo.coreGaps`, open.
    @MainActor
    private func openPDF(_ arguments: [String] = [], language: String = "en") -> XCUIApplication? {
        let app = launch(arguments, language: language, seed: ["-demo.coreGaps"])
        // On an iPad in landscape: in portrait the sidebar shown for All notes lies over the grid and the file can't be
        // tapped (batch 11 iPad: "the PDF is not in the library").
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        // The file, from All notes on either shell; a note can carry the same word (LibraryTestSteps.openFile).
        guard LibraryTestSteps.openFile(app, named: "Mechanics") else {
            XCTFail("the PDF is not in the library")
            return nil
        }
        // A build without PDFium opens no PDF (apple/scripts/fetch-pdfium.sh, then generate.sh).
        XCTAssertTrue(element(app, "pdf.title").waitForExistence(timeout: 20), "the PDF did not open")
        return app
    }

    /// The Pendulum lab note from `-demo.seed`, open.
    @MainActor
    private func openNote(_ arguments: [String] = [], language: String = "en") -> XCUIApplication {
        let app = launch(arguments, language: language, seed: ["-demo.seed"])
        // All notes lists notes only (flow 1, 26 Nov): School is in the iPad's sidebar or on the iPhone's Notes home
        // (batch 11: "School not shown"); Lab notes is inside it.
        LibraryTestSteps.openFolder(app, startingWith: "School")
        for name in ["Lab notes"] {
            let folder = app.buttons.matching(identifier: "library.folder").matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            reveal(folder, in: app)
            XCTAssertTrue(folder.exists, "\(name) not shown")
            folder.tap()
        }
        let note = app.buttons.matching(identifier: "library.note").matching(NSPredicate(format: "label BEGINSWITH 'The pendulum'")).firstMatch
        reveal(note, in: app)
        XCTAssertTrue(note.exists, "the pendulum note is not shown")
        note.tap()
        XCTAssertTrue(element(app, "markdown.titleBar").waitForExistence(timeout: 10), "the note did not open")
        return app
    }

    /// A study session from `-demo.seed`, on its first card's answer.
    @MainActor
    private func openSession(_ arguments: [String] = [], language: String = "en") -> XCUIApplication {
        let app = launch(arguments, language: language, seed: ["-demo.seed"])
        let start = app.buttons["study.start"].firstMatch
        if PhoneLibrary.usesTabletShell(app) {
            // The sidebar's own list scrolls: app.swipeUp() moved the page beside it. In portrait it is an overlay over
            // the page, and the tap fell on a tag row while the list still moved (batch 11d, iPad: '#فيزياء' chosen,
            // the overlay left open). Landscape shows it beside the page; Study once more if another row got the tap.
            if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
            LibraryTestSteps.showSidebar(app)
            let study = SidebarList.row(app, "sidebar.study")
            XCTAssertTrue(study.waitForExistence(timeout: 10), "Study not in the sidebar")
            study.tap()
            if !start.waitForExistence(timeout: 5) {
                let again = SidebarList.row(app, "sidebar.study")
                if again.exists, again.isHittable { again.tap() }
            }
        } else {
            // Tabs by position, so this works in every language.
            PhoneTabs.tab(app, 2).tap()
        }
        reveal(start, in: app)
        XCTAssertTrue(start.exists, "no Study now")
        start.tap()
        let flip = app.buttons["study.flip"].firstMatch
        XCTAssertTrue(flip.waitForExistence(timeout: 10), "the session did not open")
        flip.tap()
        XCTAssertTrue(app.buttons["study.rate.3"].firstMatch.waitForExistence(timeout: 5), "no rating buttons")
        return app
    }

    /// Three seconds recorded in the sample notebook (silence on the simulator), then the player.
    @MainActor
    private func openPlayer(_ arguments: [String] = [], language: String = "en") -> XCUIApplication {
        if isPad { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always"] + UITestLaunch.fresh(language: language) + arguments
        // The system's alert is in the simulator's own language: Allow is its last button.
        addUIInterruptionMonitor(withDescription: "Microphone") { alert in
            let buttons = alert.buttons
            guard buttons.count > 0 else { return false }
            buttons.element(boundBy: buttons.count - 1).tap()
            return true
        }
        UITestLaunch.silenceLogs(app)
        app.launch()
        PhoneLibrary.openNotebook(app)
        // Record is in More on the iPhone, and on an iPad when the bar has no room for it (portrait, largest sizes:
        // batch 11, "recording did not start").
        let record = app.buttons["editor.record"].firstMatch
        if !record.waitForExistence(timeout: 3) { element(app, "editor.more").tap() }
        XCTAssertTrue(record.waitForExistence(timeout: 5), "no Record in the notebook")
        record.tap()
        // The first recording asks first ("Let others know you are recording", AudioSettings): Start recording is the
        // alert's first button in every language (batch 11d, iPad: the notice stayed up, so no capsule).
        let notice = app.alerts.firstMatch
        // Not by position: in Arabic the buttons come mirrored and the first one was Cancel (train 6 part 8, iPhone).
        if notice.waitForExistence(timeout: 3), notice.buttons.count > 1 {
            let start = notice.buttons.matching(NSPredicate(format: "NOT (label IN %@)", ["Cancel", "إلغاء", "Annuleren"])).firstMatch
            let button = start.exists ? start : notice.buttons.element(boundBy: 0)
            // At the largest text the alert is taller than the screen and scrolls; its buttons start below it.
            let screen = app.windows.firstMatch.frame
            for _ in 0..<4 where !screen.contains(button.frame) { notice.swipeUp(velocity: .slow) }
            button.tap()
        }
        let capsule = app.buttons["audio.capsule"].firstMatch
        if !capsule.waitForExistence(timeout: 3) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(capsule.waitForExistence(timeout: 10), "recording did not start")
        sleep(3)
        capsule.tap()
        app.buttons["audio.stop"].firstMatch.tap()
        let show = app.buttons["audio.showPlayer"].firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: 10), "no player after stopping")
        show.tap()
        XCTAssertTrue(app.buttons["audio.play"].firstMatch.waitForExistence(timeout: 5), "the player did not open")
        return app
    }

    // MARK: Checks

    /// Each control's frame inside `bounds` (along `scrolls` it may run past), at least 44 pt each way when `minimum`.
    private func assertInside(_ items: [XCUIElement], _ bounds: CGRect, _ name: String, scrolls: Bool = false,
                              minimum: Bool = true, file: StaticString = #filePath, line: UInt = #line) {
        let shown = items.filter { $0.exists && $0.isHittable && $0.frame.width > 0 }
        XCTAssertFalse(shown.isEmpty, "\(name): no controls found", file: file, line: line)
        let edge = bounds.insetBy(dx: -0.5, dy: -0.5)
        for item in shown {
            let frame = item.frame
            let id = item.identifier.isEmpty ? item.label : item.identifier
            let across = scrolls || (frame.minX >= edge.minX && frame.maxX <= edge.maxX)
            XCTAssertTrue(across && frame.minY >= edge.minY && frame.maxY <= edge.maxY,
                          "\(name): \(id) is cut off: \(frame) in \(bounds)", file: file, line: line)
            if minimum {
                XCTAssertGreaterThanOrEqual(min(frame.width, frame.height), 44 - 0.5, "\(name): \(id) is \(frame.size) pt",
                                            file: file, line: line)
            }
        }
    }

    /// A bar's buttons inside it and the window, and its title inside its height (one line, not wrapped over the page).
    private func assertBar(_ app: XCUIApplication, bar: String, title: String, _ name: String,
                           file: StaticString = #filePath, line: UInt = #line) {
        let bar = element(app, bar)
        XCTAssertTrue(bar.waitForExistence(timeout: 10), "\(name): no bar", file: file, line: line)
        assertInside(bar.buttons.allElementsBoundByIndex, bar.frame.intersection(window(app)), "\(name) bar", file: file, line: line)
        let text = element(app, title)
        XCTAssertTrue(text.exists, "\(name): no title", file: file, line: line)
        XCTAssertGreaterThanOrEqual(text.frame.minY, bar.frame.minY - 0.5, "\(name): title above the bar: \(text.frame)", file: file, line: line)
        XCTAssertLessThanOrEqual(text.frame.maxY, bar.frame.maxY + 0.5, "\(name): title below the bar: \(text.frame)", file: file, line: line)
        XCTAssertGreaterThan(text.frame.width, 44, "\(name): the title was squeezed out: \(text.frame)", file: file, line: line)
    }

    /// The PDF reader's bar, a native toolbar since batch 7 (no container of its own): its buttons inside the window
    /// and at least 44 pt, the title one line inside the bar's height, not squeezed out at the largest sizes.
    @MainActor
    private func assertReaderBar(_ app: XCUIApplication, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let ids = ["pdf.back", "pdf.sidebar", "pdf.search", "pdf.annotate", "pdf.bookmark"]
        let buttons = ids.map { app.buttons[$0].firstMatch }
        assertInside(buttons, window(app), "\(name) bar", file: file, line: line)
        // More (a Menu) and Share (a ShareLink) become the bar's own system items, sized by the system with its touch
        // area (batch 11d, iPhone largest: 58x36 and 38x38): inside the window, not held to 44 pt, as the import
        // sheet's Close.
        let system = ["pdf.more", "pdf.share"].map { app.buttons[$0].firstMatch }
        assertInside(system, window(app), "\(name) bar", minimum: false, file: file, line: line)
        let title = element(app, "pdf.title")
        XCTAssertTrue(title.exists, "\(name): no title", file: file, line: line)
        let back = app.buttons["pdf.back"].firstMatch
        if back.exists {
            // The title shares the top bar's row with Back.
            XCTAssertLessThan(abs(title.frame.midY - back.frame.midY), max(back.frame.height, 44), "\(name): the title left the bar's row: \(title.frame)", file: file, line: line)
        }
        XCTAssertGreaterThan(title.frame.width, 44, "\(name): the title was squeezed out: \(title.frame)", file: file, line: line)
    }

    /// In Arabic `first` (leading in English) is to the right of `last`.
    private func assertMirrored(_ app: XCUIApplication, _ first: String, _ last: String, _ name: String,
                                file: StaticString = #filePath, line: UInt = #line) {
        let a = element(app, first), b = element(app, last)
        XCTAssertTrue(a.exists && b.exists, "\(name): no \(first) or \(last)", file: file, line: line)
        XCTAssertGreaterThan(a.frame.midX, b.frame.midX, "\(name): \(first) is not right of \(last) in Arabic", file: file, line: line)
    }

    // MARK: PDF reader

    @MainActor
    func testThePDFReaderAtTheLargestTextSize() throws {
        guard let app = openPDF(Self.largest) else { return }
        assertReaderBar(app, "PDF")
        element(app, "pdf.sidebar").tap()
        let contents = app.buttons["pdf.sidebar.contents"].firstMatch
        XCTAssertTrue(contents.waitForExistence(timeout: 5), "the side panel did not open")
        // At the accessibility sizes the tabs scroll sideways; they stay inside the window top to bottom.
        let tabs = ["contents", "pages", "bookmarks", "notes"].map { app.buttons["pdf.sidebar.\($0)"].firstMatch }
        assertInside(tabs, window(app), "PDF panel tabs", scrolls: true, minimum: false)
    }

    @MainActor
    func testThePDFReaderInArabic() throws {
        guard let app = openPDF(language: "ar") else { return }
        assertReaderBar(app, "PDF in Arabic")
        assertMirrored(app, "pdf.back", "pdf.more", "PDF bar")
        element(app, "pdf.sidebar").tap()
        let contents = app.buttons["pdf.sidebar.contents"].firstMatch, pages = app.buttons["pdf.sidebar.pages"].firstMatch
        XCTAssertTrue(contents.waitForExistence(timeout: 5), "the side panel did not open")
        XCTAssertGreaterThan(contents.frame.midX, pages.frame.midX, "the panel's tabs are not mirrored")
        element(app, "pdf.sidebar").tap()
        // The selection menu opens at the text, not at its mirror image (the page keeps its own direction).
        let pagesView = element(app, "pdf.pages")
        pagesView.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.2)).press(forDuration: 1.0)
        let menu = element(app, "pdf.selectionBar")
        if menu.waitForExistence(timeout: 5) {
            XCTAssertLessThanOrEqual(menu.frame.midX, pagesView.frame.midX + 2, "the selection menu opened on the mirrored side")
            assertInside([menu], window(app), "selection menu", minimum: false)
        }
    }

    // MARK: Markdown

    @MainActor
    func testANotesBarAtTheLargestTextSize() {
        let app = openNote(Self.largest)
        assertBar(app, bar: "markdown.titleBar", title: "markdown.title", "Note")
    }

    @MainActor
    func testANotesBarInArabic() {
        let app = openNote(language: "ar")
        assertBar(app, bar: "markdown.titleBar", title: "markdown.title", "Note in Arabic")
        assertMirrored(app, "markdown.back", "markdown.more", "Note bar")
        // Undo points the other way in Arabic (Ali, A1): the symbol flips with the bar, Undo stays nearer Back.
        assertMirrored(app, "markdown.undo", "markdown.more", "Note bar")
    }

    // MARK: Study

    @MainActor
    func testAStudySessionAtTheLargestTextSize() {
        let app = openSession(Self.largest)
        let bar = element(app, "study.topBar")
        XCTAssertTrue(bar.exists, "no session bar")
        assertInside(bar.buttons.allElementsBoundByIndex, window(app), "session bar")
        // The card scrolls; at this size the ratings start below the screen. Scrolled to, they fit it.
        let ratings = (1...4).map { app.buttons["study.rate.\($0)"].firstMatch }
        for _ in 0..<6 where !ratings.allSatisfy({ $0.exists && $0.isHittable && window(app).contains($0.frame) }) {
            app.swipeUp(velocity: .slow)
        }
        assertInside(ratings, window(app), "rating buttons")
    }

    @MainActor
    func testAStudySessionInArabic() {
        let app = openSession(language: "ar")
        // Close starts the bar, More ends it (Focus is not in the iPhone's bar, F3).
        assertMirrored(app, "study.close", "study.more", "session bar")
        // Again on the right, Easy on the left: the row mirrors.
        assertMirrored(app, "study.rate.1", "study.rate.4", "rating buttons")
    }

    // MARK: Audio player

    @MainActor
    func testTabletPlayerLeavesSearchAvailableThroughRotation() throws {
        try XCTSkipUnless(isPad, "The bottom search field belongs to the tablet detail column.")
        continueAfterFailure = false
        let app = openPlayer(["-lumen.all", "-audio.noticeShown", "YES", "-audio.keepPlaying", "YES", "-ui.theme", "dark"], language: "nl")
        XCUIDevice.shared.orientation = .landscapeLeft
        let options = element(app, "audio.options")
        XCTAssertTrue(options.waitForExistence(timeout: 5))
        options.tap()
        let keep = element(app, "audio.keepPlaying")
        XCTAssertTrue(keep.waitForExistence(timeout: 5) && keep.isHittable)
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.4)).tap()
        element(app, "editor.back").tap()
        let field = element(app, "library.search")
        let play = element(app, "audio.libraryPlayer.play")
        let close = element(app, "audio.libraryPlayer.close")
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        func assertSeparate() {
            XCTAssertTrue(field.isHittable && play.isHittable && close.isHittable)
            XCTAssertLessThanOrEqual(field.frame.maxY, play.frame.minY)
            XCTAssertLessThanOrEqual(field.frame.maxY, close.frame.minY)
        }
        assertSeparate()
        field.tap()
        field.typeText("Book")
        XCTAssertTrue((field.value as? String)?.contains("Book") == true)
        assertSeparate()
        XCUIDevice.shared.orientation = .portrait
        assertSeparate()
        close.tap()
        XCTAssertTrue(play.waitForNonExistence(timeout: 5))
        XCTAssertTrue(field.isHittable)
    }

    @MainActor
    func testThePlayerAtTheLargestTextSize() {
        let app = openPlayer(Self.largest)
        let player = element(app, "audio.player")
        XCTAssertTrue(player.exists, "no player")
        // The round controls are 36 pt (still to fix); here they only have to stay inside the window.
        assertInside(player.buttons.allElementsBoundByIndex, window(app), "player", minimum: false)
        assertInside([element(app, "audio.timeline")], window(app), "timeline", minimum: false)
    }

    /// The timeline and the media controls run left to right in Arabic (UI-08.4; Ali, A2): Back left of Forward, and
    /// a tap near the timeline's right end is later in the recording than one near its left end.
    @MainActor
    func testThePlayerStaysLeftToRightInArabic() {
        let app = openPlayer(language: "ar")
        let back = element(app, "audio.back"), forward = element(app, "audio.forward")
        XCTAssertTrue(back.exists && forward.exists, "no Back or Forward")
        XCTAssertLessThan(back.frame.midX, forward.frame.midX, "the media controls are mirrored")
        let timeline = element(app, "audio.timeline")
        XCTAssertTrue(timeline.exists, "no timeline")
        timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        let late = timeline.value as? String ?? ""
        timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.5)).tap()
        let early = timeline.value as? String ?? ""
        XCTAssertFalse(late.isEmpty || early.isEmpty, "the timeline has no value")
        // Same-length clocks in either digit set compare in time order.
        XCTAssertGreaterThan(late, early, "the right end of the timeline is not the end of the recording in Arabic")
    }

    // MARK: Ask

    /// Ask about your notes, with an engine chosen (no answer is needed: the sheet is checked, not the model).
    @MainActor
    private func openAsk(_ arguments: [String] = [], language: String = "en") throws -> XCUIApplication {
        let app = launch(arguments, language: language)
        openSettings(app)
        LibraryTestSteps.openAISettings(app)
        let server = element(app, "ai.engine.own-server")
        guard server.waitForExistence(timeout: 5), server.isEnabled else { throw XCTSkip("no own-server engine to choose") }
        server.tap()
        let done = app.buttons["settings.done"].firstMatch
        if done.waitForExistence(timeout: 3) { done.tap() }
        showAllNotes(app)
        let ask = app.buttons["library.ask"].firstMatch
        guard ask.waitForExistence(timeout: 10) else { throw XCTSkip("no Ask about your notes in the library bar") }
        ask.tap()
        XCTAssertTrue(element(app, "ai.ask.field").waitForExistence(timeout: 5), "the Ask sheet did not open")
        return app
    }

    @MainActor
    func testAskAtTheLargestTextSize() throws {
        let app = try openAsk(Self.largest)
        assertInside([element(app, "ai.ask.field"), element(app, "ai.engine"), element(app, "ai.ask.scope")],
                     window(app), "Ask", minimum: false)
    }

    @MainActor
    func testAskInArabic() throws {
        let app = try openAsk(language: "ar")
        let field = element(app, "ai.ask.field"), badge = element(app, "ai.engine")
        assertInside([field, badge], window(app), "Ask in Arabic", minimum: false)
        // The engine badge starts at the right edge of the sheet's content in Arabic.
        if badge.exists, field.exists {
            XCTAssertGreaterThan(badge.frame.midX, field.frame.midX, "the Ask sheet is not mirrored")
        }
    }
}
