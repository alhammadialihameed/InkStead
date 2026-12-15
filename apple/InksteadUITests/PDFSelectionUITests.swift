// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Marking words in the PDF reader (flow 4, Mark A1, P1, P4, P5): the selection bar without mark buttons, a color that
/// highlights and opens the editor, More with Underline, Search the book and Share, the Look up card that asks before
/// Safari, and the Pencil writing while reading.
final class PDFSelectionUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-lumen.fresh"]
        app.launchArguments += ["-demo.coreGaps"]
        app.launchArguments += UITestLaunch.fresh()
        app.launchArguments += ["-pdf.readerHint.shown", "YES"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        return app
    }

    /// Opens Mechanics.pdf and long presses a line of its first page: the selection bar.
    @MainActor
    private func selectALine(_ app: XCUIApplication) throws -> XCUIElement {
        // The file, from All notes on either shell (r16: the iPhone starts on the Notes home).
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: "Mechanics"), "the PDF is not in the library")
        let opened = app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20)
        if !opened, app.descendants(matching: .any)["pdf.damaged"].exists {
            throw XCTSkip("this build has no PDF engine (apple/scripts/fetch-pdfium.sh, then generate.sh)")
        }
        XCTAssertTrue(opened, "PDF not opened")
        sleep(1)
        // An iPad can open with the page strip beside the page; it closes with the highlight editor, the page moves,
        // and a later tap at the same offset missed the mark (train 6 part 4: only "A" was marked). Closed first,
        // so the press and the tap see the same page.
        let strip = app.descendants(matching: .any)["pdf.strip"].firstMatch
        if strip.exists, strip.isHittable, app.buttons["pdf.sidebar"].firstMatch.isHittable {
            app.buttons["pdf.sidebar"].firstMatch.tap()
            _ = strip.waitForNonExistence(timeout: 3)
            sleep(1)
        }
        let pages = app.descendants(matching: .any)["pdf.pages"].firstMatch
        pages.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.2)).press(forDuration: 1.0)
        let bar = app.descendants(matching: .any)["pdf.selectionBar"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "no selection bar")
        return bar
    }

    /// The editor by the words: its style control and the named colors.
    @MainActor
    private func editor(_ app: XCUIApplication) -> XCUIElement {
        app.otherElements["pdf.highlight.kind"].firstMatch
    }

    /// One tap on a color highlights the words and opens the editor with that color chosen by name.
    @MainActor
    func testAColorHighlightsAndOpensTheEditor() throws {
        let app = launch()
        let bar = try selectALine(app)
        XCTAssertFalse(app.buttons["pdf.mark.strikethrough"].exists, "Strikethrough is still on the bar")
        XCTAssertFalse(bar.buttons["pdf.mark.underline"].exists, "Underline is still on the bar")
        let pink = app.buttons["pdf.highlight.pink"].firstMatch
        XCTAssertTrue(pink.exists, "no Pink on the bar")
        pink.tap()
        XCTAssertTrue(editor(app).waitForExistence(timeout: 5), "the editor did not open after a color")
        // On an iPhone the editor is a half-height sheet whose Form makes only the rows on screen: the colors below
        // the fold were not in the tree (r21 iPhone: "no named color rows"). Full height first.
        let grabber = app.buttons["Sheet Grabber"].firstMatch
        if grabber.exists, (grabber.value as? String) == "Half screen" {
            grabber.tap()
            let full = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", "Half screen"), object: grabber)
            _ = XCTWaiter().wait(for: [full], timeout: 3)
        }
        let chosen = app.buttons["pdf.highlight.color.pink"].firstMatch
        XCTAssertTrue(chosen.waitForExistence(timeout: 3), "no named color rows")
        XCTAssertTrue(chosen.isSelected, "Pink is not the chosen color")
        XCTAssertTrue(app.buttons["pdf.highlight.flashcard"].exists, "no Flashcard in the editor")
        XCTAssertTrue(app.buttons["pdf.highlight.delete"].exists, "no Delete in the editor")
        app.buttons["pdf.highlight.done"].firstMatch.tap()
        XCTAssertTrue(editor(app).waitForNonExistence(timeout: 3), "Done did not close the editor")

        // A tap on the highlight opens it again. Once the sheet has gone and the page takes a tap: a tap while the
        // sheet still closed landed on the reader's bar on the Duo's cover (r25: the reader closed).
        let pages = app.descendants(matching: .any)["pdf.pages"].firstMatch
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND hittable == true"), object: pages)
        XCTAssertEqual(XCTWaiter().wait(for: [ready], timeout: 5), .completed, "the page did not come back after Done")
        Thread.sleep(forTimeInterval: 0.5)
        // A tap has to land inside the mark, where a long press only needed the nearest word: on the Duo's cover the
        // page is smaller and 0.2 fell 8 pt under "simple" (r26 picture). A little higher where it missed.
        // The mark itself, where the page now is (an element since train 6: the page strip, bars and restored scroll
        // moved the page under a fixed offset); the old offsets stay as a fallback.
        let mark = app.descendants(matching: .any)["pdf.mark"].firstMatch
        if mark.waitForExistence(timeout: 5) { mark.tap(); _ = editor(app).waitForExistence(timeout: 2) }
        for dy in [0.2, 0.17, 0.14] where !editor(app).exists {
            guard pages.exists, pages.isHittable else { break }
            pages.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: dy)).tap()
            _ = editor(app).waitForExistence(timeout: 2)
        }
        if !editor(app).exists {
            // Kept for the report: what the taps left on screen.
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "after the tap on the highlight"
            shot.lifetime = .keepAlways
            add(shot)
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "tree after the tap on the highlight"
            tree.lifetime = .keepAlways
            add(tree)
        }
        XCTAssertTrue(editor(app).waitForExistence(timeout: 5), "a tap on the highlight did not open it")
    }

    /// P4: More holds Underline, Search the book and Share; Underline opens the editor on Underline, where Strike is.
    @MainActor
    func testSelectionMoreHasUnderlineSearchAndShare() throws {
        let app = launch()
        _ = try selectALine(app)
        app.buttons["pdf.selection.more"].firstMatch.tap()
        let underline = app.buttons["pdf.mark.underline"].firstMatch
        XCTAssertTrue(underline.waitForExistence(timeout: 5), "no Underline in More")
        XCTAssertTrue(app.buttons["pdf.selection.searchBook"].firstMatch.exists, "no Search the book in More")
        XCTAssertTrue(app.descendants(matching: .any)["pdf.selection.share"].firstMatch.exists, "no Share in More")
        underline.tap()
        let kind = editor(app)
        XCTAssertTrue(kind.waitForExistence(timeout: 5), "the editor did not open after Underline")
        XCTAssertTrue(kind.buttons["Underline"].isSelected, "the mark is not an underline")
        kind.buttons["Strike"].tap()
        XCTAssertTrue(kind.buttons["Strike"].waitUntilSelected(true), "the mark did not become a strikethrough")
        app.buttons["pdf.highlight.done"].firstMatch.tap()
        XCTAssertTrue(kind.waitForNonExistence(timeout: 3))
    }

    /// Search the book from More: the search panel with the selected words.
    @MainActor
    func testSearchTheBookOpensTheSearchWithTheWords() throws {
        let app = launch()
        _ = try selectALine(app)
        app.buttons["pdf.selection.more"].firstMatch.tap()
        let search = app.buttons["pdf.selection.searchBook"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        let field = app.descendants(matching: .any)["pdf.search.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the search panel did not open (the reader follows model.searchRequest)")
        XCTAssertFalse((field.value as? String ?? "").isEmpty, "the search has no words")
    }

    /// P5: the Look up card with This book, My notes and the web; the web asks before Safari opens.
    @MainActor
    func testLookUpOffersThisBookMyNotesAndTheWebAndAsksBeforeSafari() throws {
        let app = launch()
        _ = try selectALine(app)
        app.buttons["pdf.selection.lookUp"].firstMatch.tap()
        let card = app.descendants(matching: .any)["pdf.lookUp"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "no Look up card")
        for row in ["Search this book", "My notes", "Search the web"] {
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", row)).firstMatch.exists, "no \(row)")
        }
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Search the web")).firstMatch.tap()
        let open = app.buttons["Open Safari"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 5), "the web did not ask first")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(open.waitForNonExistence(timeout: 3), "Cancel did not close the question")
        XCTAssertTrue(card.exists, "Cancel closed the card too")
    }

    /// P1: while reading, a finger does not write (it selects and scrolls). The Pencil writing is covered by the
    /// unit tests; the simulator has no Pencil.
    @MainActor
    func testThePencilWritesInReadingMode() throws {
        let app = launch()
        _ = try selectALine(app)
        app.descendants(matching: .any)["pdf.pages"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap()
        let pages = app.descendants(matching: .any)["pdf.pages"].firstMatch
        pages.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: pages.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.55)))
        let annotate = app.buttons["pdf.annotate"].firstMatch
        XCTAssertTrue(annotate.waitForExistence(timeout: 5))
        annotate.tap()
        let undo = app.buttons["pdf.undo"].firstMatch
        if undo.waitForExistence(timeout: 3) {
            XCTAssertFalse(undo.isEnabled, "a finger wrote while reading")
        }
        throw XCTSkip("the Pencil writing while reading needs a device with an Apple Pencil")
    }
}

private extension XCUIElement {
    /// Waits until the element is (or is not) selected.
    func waitUntilSelected(_ selected: Bool, timeout: TimeInterval = 5) -> Bool {
        let predicate = NSPredicate(format: "isSelected == %@", NSNumber(value: selected))
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: self)], timeout: timeout) == .completed
    }
}
