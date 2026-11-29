// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The empty, error and offline states of flows 3 to 5 on Apple (docs/release/states.md): Markdown, PDF and ePub,
/// recording and search. Each test opens the state and checks its words or its id. States a simulator can't reach
/// (a call taking the microphone, DRM, an engine that can't be reached) are forced with `-test.state <name>`, which
/// only debug builds read (SNTestState in the app); the app then takes its own path for that state.
///
/// English, every device: the tablet layout through the sidebar, the iPhone through its tabs.
final class StatesNotesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    // MARK: Flow 3, Markdown

    /// `md-simple-empty`: a new note says how to start.
    @MainActor
    func testANewNoteSaysHowToStart() throws {
        let app = launch(["-demo.seed", "-markdown.editorMode", "simple"])
        newNote(app)
        assertShows(app, "Start writing, or type / for blocks.")
    }

    /// `md-link-none`: a link to a name no note has offers to make that note.
    @MainActor
    func testALinkWithNoMatchOffersToMakeTheNote() throws {
        let app = launch(["-demo.seed", "-markdown.editorMode", "simple"])
        newNote(app)
        let text = typeInNote(app, "[[zqxjv")
        XCTAssertTrue(element(app, "linkPicker.create").waitForExistence(timeout: 5), "no Create note for a name without a match")
        XCTAssertTrue(element(app, "linkPicker.create").label.contains("zqxjv"), element(app, "linkPicker.create").label)
        text.typeText(XCUIKeyboardKey.escape.rawValue)
    }

    /// `md-links-empty` and `md-graph-empty`: Note info of a note nothing links to, and its graph.
    @MainActor
    func testNoteInfoOfANewNoteSaysNothingLinksHereYet() throws {
        let app = launch(["-demo.seed", "-markdown.editorMode", "simple"])
        newNote(app)
        typeInNote(app, "Alone")
        tap(app.buttons["markdown.info"], "no Note info")
        XCTAssertTrue(element(app, "markdown.infoPanel").waitForExistence(timeout: 5), "Note info did not open")
        assertShows(app, "No notes link here yet")
        let graphTab = element(app, "info.tab").buttons["Graph"].firstMatch
        tap(graphTab, "no Graph tab in Note info")
        XCTAssertTrue(element(app, "graph.empty").waitForExistence(timeout: 5), "the graph does not say there are no links")
    }

    /// `md-diagram-error`: a diagram with a mistake keeps its place and says what is wrong.
    @MainActor
    func testADiagramWithAMistakeSaysWhatIsWrong() throws {
        let app = launch(["-demo.seed", "-markdown.editorMode", "simple"])
        newNote(app)
        typeInNote(app, "```mermaid\nflowchart LR\n  A -->\n```\n\nAfter the diagram")
        let diagram = element(app, "markdown.diagram")
        XCTAssertTrue(diagram.waitForExistence(timeout: 10), "no diagram block")
        let reason = NSPredicate(format: "value != nil AND value != ''")
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: reason, object: diagram)], timeout: 15),
                       .completed, "the diagram does not say what is wrong")
    }

    /// `base-empty`: a base whose search matches no note says so, not an empty table.
    @MainActor
    func testABaseThatMatchesNothingSaysSo() throws {
        let app = launch(["-demo.seed"])
        LibraryTestSteps.openFolder(app, startingWith: "School")
        let labs = app.buttons.matching(identifier: "library.folder").matching(NSPredicate(format: "label BEGINSWITH 'Lab notes'")).firstMatch
        tap(labs, "Lab notes not shown")
        let base = app.buttons.matching(identifier: "library.file").matching(NSPredicate(format: "label CONTAINS 'Lab notes.base'")).firstMatch
        reveal(base, in: app)
        tap(base, "the base is not in Lab notes")
        tap(app.buttons["base.search"], "no Search in the base")
        let field = app.descendants(matching: .any)["base.searchField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no search field in the base")
        field.tap()
        app.typeText("zqxjv")
        assertShows(app, "No notes match")
    }

    // MARK: Flow 4, PDF and ePub

    /// `pdf-loading`: a PDF that takes a while says it is opening, on the page's shape.
    @MainActor
    func testAPDFThatTakesAWhileSaysItIsOpening() throws {
        let app = launch(["-demo.coreGaps", "-pdf.readerHint.shown", "YES", "-test.state", "pdfOpening"])
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: "Mechanics"), "the PDF is not in the library")
        let opening = element(app, "pdf.opening")
        XCTAssertTrue(opening.waitForExistence(timeout: 10), "no opening card")
        XCTAssertTrue(opening.label.contains("Opening"), opening.label)
    }

    /// `pdf-contents-none`, the empty bookmarks and `pdf-notes-empty`: a PDF without an outline, bookmarks or notes.
    @MainActor
    func testAPDFWithoutContentsBookmarksOrNotesSaysSo() throws {
        let app = launch(["-demo.coreGaps", "-pdf.readerHint.shown", "YES"])
        try openMechanics(app)
        openPDFSidebar("contents", app)
        XCTAssertTrue(element(app, "pdf.contents.none").waitForExistence(timeout: 5), "no line saying the PDF has no contents")
        app.buttons["pdf.sidebar.bookmarks"].firstMatch.tap()
        XCTAssertTrue(element(app, "pdf.bookmarks.none").waitForExistence(timeout: 5), "no line saying there are no bookmarks")
        app.buttons["pdf.sidebar.notes"].firstMatch.tap()
        XCTAssertTrue(element(app, "pdf.notes.none").waitForExistence(timeout: 5), "no line saying there are no notes")
        assertShows(app, "No notes on this PDF yet")
    }

    /// `epub-error`: a book with DRM says why it can't be opened and what to do instead.
    @MainActor
    func testABookWithDRMSaysWhyItCantBeOpened() throws {
        let app = launch(["-demo.epubReader", "-test.state", "epubDRM"])
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: "Timekeeping"), "the book is not in the library")
        let card = element(app, "epub.drm")
        _ = card.waitForExistence(timeout: 20)
        if element(app, "epub.unavailable").exists { throw XCTSkip("this build has no ePub reader (the Readium packages)") }
        XCTAssertTrue(card.exists, "no card saying the book has DRM")
        assertShows(app, "Inkstead can only open ePub files without DRM.")
        tap(app.buttons["epub.state.close"], "no Close")
        XCTAssertTrue(card.waitForNonExistence(timeout: 5), "Close did not close the book")
    }

    /// The ePub's contents when the book has none.
    @MainActor
    func testABookWithoutContentsSaysSo() throws {
        let app = launch(["-demo.epubReader", "-test.state", "epubNoContents"])
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: "Timekeeping"), "the book is not in the library")
        let title = element(app, "epub.title")
        _ = title.waitForExistence(timeout: 20)
        if element(app, "epub.unavailable").exists { throw XCTSkip("this build has no ePub reader (the Readium packages)") }
        XCTAssertTrue(title.exists, "the book did not open")
        tap(app.buttons["epub.contents"], "no Contents")
        assertShows(app, "No contents")
    }

    // MARK: Flow 5, Recording and search

    /// `rec-mic-off`: Record with microphone access off says so and offers Settings.
    @MainActor
    func testRecordingWithTheMicrophoneOffSaysHowToTurnItOn() throws {
        let app = launch(["-audio.noticeShown", "YES", "-test.state", "micOff"])
        _ = PhoneLibrary.openNotebook(app)
        tapRecord(app)
        assertShows(app, "Microphone access is off")
        XCTAssertTrue(app.buttons["Open Settings"].firstMatch.exists, "no Open Settings")
    }

    /// `rec-interrupted`: a call that takes the microphone pauses the recording and says what is saved.
    @MainActor
    func testACallThatTakesTheMicrophoneSaysWhatIsSaved() throws {
        allowMicrophone()
        let app = launch(["-audio.noticeShown", "YES", "-test.state", "recordingInterrupted"])
        _ = PhoneLibrary.openNotebook(app)
        let capsule = startRecording(app)
        assertShows(app, "Paused by another app", timeout: 10, orOpen: capsule)
        if !app.buttons["audio.stop"].firstMatch.exists { capsule.tap() }
        assertShows(app, "A call took the microphone. Everything up to", timeout: 5)
    }

    /// `recordings-empty`: the transcript of a notebook without recordings says how to get one.
    @MainActor
    func testATranscriptWithoutRecordingsSaysHowToGetOne() throws {
        let app = launch()
        _ = PhoneLibrary.openNotebook(app)
        try openTranscript(app)
        assertShows(app, "No recordings yet")
        assertShows(app, "Record in this notebook, then its transcript shows here.")
    }

    /// `transcript-error`: a recording without speech says what to try.
    @MainActor
    func testARecordingWithoutSpeechSaysWhatToTry() throws {
        allowMicrophone()
        let app = launch(["-audio.noticeShown", "YES", "-test.state", "transcriptNoSpeech"])
        _ = PhoneLibrary.openNotebook(app)
        let capsule = startRecording(app)
        sleep(2)
        capsule.tap()
        tap(app.buttons["audio.stop"], "no Stop on the recording card")
        XCTAssertTrue(app.buttons["audio.showPlayer"].firstMatch.waitForExistence(timeout: 10), "the recording did not stop")
        try openTranscript(app)
        assertShows(app, "No speech found in this recording")
        assertShows(app, "It may be silent or too quiet.")
        XCTAssertTrue(app.buttons["Transcribe again"].firstMatch.exists, "no Transcribe again")
    }

    /// `voice-empty`, `voice-phone-empty`: Voice notes before the first one says what it is for and how to start.
    @MainActor
    func testVoiceNotesBeforeTheFirstSayHowToStart() throws {
        let app = launch()
        open(app, sidebar: "voiceNotes", tab: "Voice")
        assertShows(app, "Say it, and it is written down")
    }

    /// `quick-switcher-none`: no name matches, so Create note with the typed name comes first.
    @MainActor
    func testTheQuickSwitcherWithoutAMatchOffersANewNote() throws {
        let app = launch(["-demo.seed"])
        if !PhoneLibrary.usesTabletShell(app) { PhoneLibrary.showNotes(app) }
        tap(app.buttons["library.quickSwitcher"], "no quick switcher")
        let field = app.searchFields["switcher.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the quick switcher did not open")
        field.typeText("zqxjv")
        let create = app.buttons["switcher.create"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 5), "no Create note")
        XCTAssertTrue(create.label.contains("zqxjv"), create.label)
        XCTAssertFalse(app.buttons["switcher.item"].firstMatch.exists, "a note matched gibberish")
    }

    /// `summarize-loading`: the summary shows which step it is at, and Stop.
    @MainActor
    func testASummaryShowsItsStepsAndStop() throws {
        let app = launch(["-demo.seed", "-markdown.editorMode", "simple", "-test.state", "aiWorking"])
        newNote(app)
        typeInNote(app, "A pendulum swings.")
        openSummary(app)
        assertShows(app, "Part 2 of 3")
        XCTAssertTrue(element(app, "ai.stop").waitForExistence(timeout: 5), "no Stop while it works")
    }

    /// `ask-error`: an engine that can't be reached says so and offers Try again.
    @MainActor
    func testAnEngineThatCantBeReachedSaysSo() throws {
        let app = launch(["-demo.seed", "-markdown.editorMode", "simple", "-test.state", "aiUnreachable"])
        newNote(app)
        typeInNote(app, "A pendulum swings.")
        openSummary(app)
        assertShows(app, "Can't reach the engine")
        XCTAssertTrue(app.buttons["Try again"].firstMatch.waitForExistence(timeout: 5), "no Try again")
    }

    // MARK: Steps

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += extra + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 15) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "the library did not show")
        return app
    }

    /// A new Markdown note from New, in All notes.
    @MainActor
    private func newNote(_ app: XCUIApplication) {
        LibraryTestSteps.showAllNotes(app)
        LibraryTestSteps.newItem(app, "new.note").tap()
        XCTAssertTrue(app.buttons["markdown.back"].firstMatch.waitForExistence(timeout: 10), "the editor did not open")
    }

    @MainActor
    @discardableResult
    private func typeInNote(_ app: XCUIApplication, _ words: String) -> XCUIElement {
        let text = app.textViews["markdown.text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5), "no text in the note")
        text.tap()
        text.typeText(words)
        return text
    }

    /// More › Summarize and ask › Summarize.
    @MainActor
    private func openSummary(_ app: XCUIApplication) {
        tap(app.buttons["markdown.more"], "no More")
        tap(app.buttons["markdown.ai"], "no Summarize and ask in More")
        tap(app.buttons["markdown.summarize"], "no Summarize")
    }

    @MainActor
    private func openMechanics(_ app: XCUIApplication) throws {
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: "Mechanics"), "the PDF is not in the library")
        let opened = element(app, "pdf.title").waitForExistence(timeout: 20)
        if !opened, element(app, "pdf.damaged").exists {
            throw XCTSkip("this build has no PDF engine (apple/scripts/fetch-pdfium.sh, then generate.sh)")
        }
        XCTAssertTrue(opened, "the PDF did not open")
    }

    @MainActor
    private func openPDFSidebar(_ tab: String, _ app: XCUIApplication) {
        tap(app.buttons["pdf.sidebar"], "no Contents and pages")
        tap(app.buttons["pdf.sidebar.\(tab)"], "no \(tab) tab")
    }

    /// Record: in the bar in a regular width, in More in a compact one.
    @MainActor
    private func tapRecord(_ app: XCUIApplication) {
        let record = app.buttons["editor.record"].firstMatch
        if !record.waitForExistence(timeout: 3) { app.buttons["editor.more"].firstMatch.tap() }
        tap(record, "no Record")
    }

    /// Starts a recording and returns its capsule.
    @MainActor
    private func startRecording(_ app: XCUIApplication) -> XCUIElement {
        tapRecord(app)
        let capsule = app.buttons["audio.capsule"].firstMatch
        if !capsule.waitForExistence(timeout: 3) {
            // The permission alert is handled on the next interaction.
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(capsule.waitForExistence(timeout: 10), "recording did not start (microphone permission?)")
        return capsule
    }

    /// The system's microphone alert is in the simulator's language: Allow is its last button.
    @MainActor
    private func allowMicrophone() {
        addUIInterruptionMonitor(withDescription: "Microphone") { alert in
            let buttons = alert.buttons
            guard buttons.count > 0 else { return false }
            buttons.element(boundBy: buttons.count - 1).tap()
            return true
        }
    }

    /// The transcript beside the page: in the title bar on an iPad, in More on a phone.
    @MainActor
    private func openTranscript(_ app: XCUIApplication) throws {
        var transcript = app.buttons["editor.transcript"].firstMatch
        if !transcript.waitForExistence(timeout: 3) {
            app.buttons["editor.more"].firstMatch.tap()
            transcript = app.buttons["editor.more.transcript"].firstMatch
        }
        guard transcript.waitForExistence(timeout: 5) else {
            throw XCTSkip("this build has no speech library, so there is no transcript to open")
        }
        transcript.tap()
        XCTAssertTrue(app.buttons["transcript.close"].firstMatch.waitForExistence(timeout: 5), "the transcript did not open")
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

    /// Scrolls the folder until `element` is there (at the largest text sizes the grid is long).
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        let column = app.scrollViews.containing(NSPredicate(format: "identifier BEGINSWITH 'library.'")).firstMatch
        for _ in 0..<8 {
            if element.waitForExistence(timeout: 1), element.isHittable { break }
            if column.exists { column.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
        }
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @MainActor
    private func tap(_ element: XCUIElement, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element.firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 10), message, file: file, line: line)
        target.tap()
    }

    /// Some element on screen reads `words` (a state's title or line, in any element type). With `orOpen`, that
    /// element is tapped once if the words are not there yet (the phone's capsule opens the recording card).
    @MainActor
    private func assertShows(_ app: XCUIApplication, _ words: String, timeout: TimeInterval = 10, orOpen: XCUIElement? = nil,
                             file: StaticString = #filePath, line: UInt = #line) {
        let element = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
        if let orOpen, !element.waitForExistence(timeout: timeout / 2), orOpen.exists { orOpen.tap() }
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "‘\(words)’ is not shown", file: file, line: line)
    }
}
