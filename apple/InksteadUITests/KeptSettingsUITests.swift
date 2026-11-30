// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The owner's kept rows built in Settings (flow 8): each is opened in Settings, changed there, and checked where it
/// acts (a new book, the PDF reader, a scan, a Markdown task).
final class KeptSettingsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    // MARK: PDF and ePub

    /// Text size for new books: a book opened for the first time starts at it, and keeps that size when the setting
    /// changes afterwards.
    @MainActor
    func testTextSizeForNewBooksStartsABookThereAndStays() throws {
        let app = launch(["-demo.epubReader"])
        openDocuments(app)
        choose(app, "settings.epubTextSize", "130 %")
        closeSettings(app)
        try checkBookSize(app, "130", "a new book")

        relaunch(app)
        openDocuments(app)
        choose(app, "settings.epubTextSize", "90 %")
        closeSettings(app)
        try checkBookSize(app, "130", "the book after the setting changed")
    }

    /// The update: a book opened before the setting existed, with no size of its own, keeps the size it had, also when
    /// the setting changes afterwards.
    @MainActor
    func testABookOpenedBeforeKeepsItsTextSize() throws {
        let app = launch(["-demo.epubReader", "-demo.epubOpenedBefore"])
        try checkBookSize(app, "150", "a book opened before")
        for size in ["130 %", "90 %"] {
            relaunch(app)
            openDocuments(app)
            choose(app, "settings.epubTextSize", size)
            closeSettings(app)
            try checkBookSize(app, "150", "a book opened before, the setting at \(size)")
        }
    }

    /// Opens the demo book, waits for its text, and checks the size in Text and display.
    @MainActor
    private func checkBookSize(_ app: XCUIApplication, _ percent: String, _ what: String) throws {
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: "Timekeeping"), "the book is not in the library")
        let opened = app.descendants(matching: .any)["epub.title"].firstMatch.waitForExistence(timeout: 20)
        if app.descendants(matching: .any)["epub.unavailable"].exists { throw XCTSkip("this build has no ePub reader") }
        XCTAssertTrue(opened, "the book did not open")
        let words = app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Middle Ages")).firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 20), "the book's text is not on screen")
        let display = app.buttons["epub.typography"].firstMatch
        if display.waitForExistence(timeout: 3) {
            display.tap()
        } else {
            tap(app.buttons["epub.more"], "no More in the reader")
            tap(app.buttons["epub.more.display"], "no Text and display")
        }
        let size = app.descendants(matching: .any)["epub.size"].firstMatch
        XCTAssertTrue(size.waitForExistence(timeout: 5), "no text size")
        XCTAssertTrue((size.value as? String ?? "").contains(percent), "\(what) is not at \(percent) %: \(size.value ?? "")")
    }

    /// Quits the app and starts it again on the same library, so the reader reads the size from what was saved, not
    /// from a book still open. A book that opens by itself is closed.
    @MainActor
    private func relaunch(_ app: XCUIApplication) {
        app.terminate()
        app.launchArguments.removeAll { $0 == "-library.reset" }
        app.launch()
        let settings = app.buttons["settings.open"].firstMatch
        let back = app.buttons["epub.back"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 20) { settings.exists || back.exists || app.buttons["ToggleSidebar"].exists },
                      "the app did not start again")
        if back.waitForExistence(timeout: 2) { back.tap() }
        if !settings.waitForExistence(timeout: 5) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "the library did not show")
    }

    /// Show the page strip, off: a PDF opens without the strip.
    @MainActor
    func testWithoutThePageStripAPDFOpensWithoutIt() throws {
        let app = launch(["-demo.coreGaps", "-pdf.readerHint.shown", "YES"])
        try XCTSkipUnless(PhoneLibrary.usesTabletShell(app), "the strip shows beside the pages in the tablet layout")
        openDocuments(app)
        setSwitch(app, "settings.pdfStrip", on: false)
        closeSettings(app)
        try openPDF(app)
        XCTAssertFalse(app.descendants(matching: .any)["pdf.strip"].firstMatch.waitForExistence(timeout: 3),
                       "the strip shows although Show the page strip is off")
    }

    /// Two-finger tap in a PDF: Show or hide the page strip hides it, and a second tap brings it back.
    @MainActor
    func testATwoFingerTapShowsAndHidesTheStrip() throws {
        let app = launch(["-demo.coreGaps", "-pdf.readerHint.shown", "YES"])
        try XCTSkipUnless(PhoneLibrary.usesTabletShell(app), "the strip shows beside the pages in the tablet layout")
        openDocuments(app)
        choose(app, "settings.pdfTwoFingerTap", "Show or hide the page strip")
        closeSettings(app)
        try openPDF(app)
        let strip = app.descendants(matching: .any)["pdf.strip"].firstMatch
        XCTAssertTrue(strip.waitForExistence(timeout: 5), "no strip when the PDF opens")
        let pages = app.descendants(matching: .any)["pdf.view"].firstMatch
        pages.twoFingerTap()
        XCTAssertTrue(waitUntil { !strip.exists }, "a two-finger tap did not hide the strip")
        pages.twoFingerTap()
        XCTAssertTrue(strip.waitForExistence(timeout: 5), "a second two-finger tap did not bring the strip back")
    }

    /// Page turn: Page by page turns one page with a swipe.
    @MainActor
    func testPageByPageTurnsOnePageWithASwipe() throws {
        let app = launch(["-demo.coreGaps", "-pdf.readerHint.shown", "YES"])
        openDocuments(app)
        let turn = app.descendants(matching: .any)["settings.pdfPageTurn"].firstMatch
        scrollTo(turn, in: app)
        tap(turn.buttons.matching(NSPredicate(format: "label == %@", "Page by page")).firstMatch, "no Page by page")
        closeSettings(app)
        try openPDF(app)
        let number = app.descendants(matching: .any)["pdf.pageNumber"].firstMatch
        XCTAssertTrue(number.waitForExistence(timeout: 10), "no page number")
        XCTAssertTrue(number.label.hasPrefix("Page 1 "), number.label)
        app.descendants(matching: .any)["pdf.view"].firstMatch.swipeLeft()
        XCTAssertTrue(waitUntil { number.label.hasPrefix("Page 2 ") }, "a swipe did not turn to page 2: \(number.label)")
    }

    /// Offer to recognize text in scans, off: a scan saved without recognition opens without the question.
    @MainActor
    func testWithoutTheOfferAScanOpensWithoutTheQuestion() throws {
        let app = launch(["-scan.samples"])
        openDocuments(app)
        setSwitch(app, "settings.offerRecognize", on: false)
        closeSettings(app)
        let new = app.buttons["library.new"].firstMatch
        if !PhoneLibrary.usesTabletShell(app), !new.waitForExistence(timeout: 2) {
            PhoneLibrary.showNotes(app)
            app.buttons["notes.allNotes"].firstMatch.tap()
        }
        LibraryTestSteps.newItem(app, "new.scan").tap()
        tap(app.buttons["scan.save"], "Review scan not shown", timeout: 20)
        let recognize = app.switches["scan.save.recognize"].firstMatch
        XCTAssertTrue(recognize.waitForExistence(timeout: 5), "save sheet not shown")
        app.buttons["scan.save.pdf"].firstMatch.tap()
        if recognize.value as? String == "1" { recognize.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.5)).tap() }
        app.buttons["scan.save.go"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20), "the PDF did not open")
        XCTAssertFalse(app.descendants(matching: .any)["scan.ocr.ask"].firstMatch.waitForExistence(timeout: 5),
                       "the scan asks to recognize text although the offer is off")
    }

    /// Recognition languages: Dutch ticked on its page shows in the row.
    @MainActor
    func testRecognitionLanguagesAddDutch() throws {
        let app = launch([])
        openDocuments(app)
        let row = app.buttons["settings.ocrLanguages"].firstMatch
        scrollTo(row, in: app)
        tap(row, "no Recognition languages")
        tap(app.buttons["settings.ocrLanguage.nl"], "no Dutch on the page")
        XCTAssertTrue(app.buttons["settings.ocrLanguage.nl"].firstMatch.isSelected, "Dutch is not ticked")
        tap(app.navigationBars.buttons["BackButton"], "no Back")
        XCTAssertTrue(waitUntil { row.label.contains("Dutch") }, "the row does not list Dutch: \(row.label)")
    }

    // MARK: Markdown

    /// Write dates as: Plain date: a recognized date becomes the date itself where it was typed.
    @MainActor
    func testPlainDateWritesTheDateWhereItWasTyped() throws {
        let app = launch([])
        openGroup(app, "settings.group.markdown")
        let tasks = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Tasks and reminders")).firstMatch
        scrollTo(tasks, in: app)
        tap(tasks, "no Tasks and reminders")
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Write dates as")).firstMatch
        scrollTo(picker, in: app)
        tap(picker, "no Write dates as")
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Plain date")).firstMatch, "no Plain date")
        closeSettings(app)

        if !PhoneLibrary.usesTabletShell(app) {
            PhoneLibrary.showNotes(app)
            app.buttons["notes.allNotes"].firstMatch.tap()
        }
        tap(app.buttons["library.new"], "no New")
        tap(app.buttons["new.note"], "no Note in New")
        let text = app.textViews["markdown.text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 10), "the note did not open")
        text.tap()
        app.typeText("- [ ] Call Sam tomorrow")
        tap(app.descendants(matching: .any)["markdown.dateSuggestion"], "no date suggestion for “tomorrow”")
        let day = Self.isoDay(daysFromToday: 1)
        XCTAssertTrue(waitUntil { (text.value as? String ?? "").contains("Call Sam \(day)") },
                      "the date was not written in place: \(text.value ?? "")")
        XCTAssertFalse((text.value as? String ?? "").contains("📅"), "the date was written as a Tasks field")
    }

    // MARK: Steps

    @MainActor
    private func launch(_ extra: [String]) -> XCUIApplication {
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

    @MainActor
    private func openDocuments(_ app: XCUIApplication) {
        openGroup(app, "settings.group.documents")
    }

    /// Opens Settings and the group `id`, scrolling the list of groups to it.
    @MainActor
    private func openGroup(_ app: XCUIApplication, _ id: String) {
        tap(app.buttons["settings.open"], "no Settings")
        let group = app.buttons[id].firstMatch
        for _ in 0..<6 where !(group.exists && group.isHittable) {
            let anchor = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "settings.group.")).firstMatch
            if anchor.exists { anchor.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
            _ = group.waitForExistence(timeout: 1)
        }
        tap(group, "\(id) is not in Settings")
    }

    @MainActor
    private func closeSettings(_ app: XCUIApplication) {
        tap(app.buttons["settings.done"], "no Done in Settings")
    }

    /// A picker row: opens its menu and chooses the item reading `label`.
    @MainActor
    private func choose(_ app: XCUIApplication, _ id: String, _ label: String) {
        let row = app.buttons[id].firstMatch
        scrollTo(row, in: app)
        tap(row, "no \(id)")
        tap(app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch, "no ‘\(label)’ in \(id)")
    }

    /// A switch row, set on or off.
    @MainActor
    private func setSwitch(_ app: XCUIApplication, _ id: String, on: Bool) {
        let row = app.descendants(matching: .any)[id].firstMatch
        scrollTo(row, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5), "no \(id)")
        let isOn = { (row.value as? String) == "1" }
        if isOn() != on { row.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap() }
        XCTAssertTrue(waitUntil { isOn() == on }, "\(id) did not turn \(on ? "on" : "off")")
    }

    /// Mechanics.pdf from `-demo.coreGaps`, open.
    @MainActor
    private func openPDF(_ app: XCUIApplication) throws {
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: "Mechanics"), "the PDF is not in the library")
        XCTAssertTrue(app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20), "the PDF did not open")
        if app.descendants(matching: .any)["pdf.damaged"].exists { throw XCTSkip("this build has no PDF engine") }
    }

    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            app.swipeUp(velocity: .slow)
            _ = element.waitForExistence(timeout: 1)
        }
    }

    @MainActor
    private func tap(_ element: XCUIElement, _ message: String, timeout: TimeInterval = 10,
                     file: StaticString = #filePath, line: UInt = #line) {
        let target = element.firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: timeout), message, file: file, line: line)
        target.tap()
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

    /// "2026-11-30" for tomorrow.
    private static func isoDay(daysFromToday days: Int) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Calendar.current.date(byAdding: .day, value: days, to: Date()) ?? Date())
    }
}
