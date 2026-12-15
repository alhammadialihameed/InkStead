// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The PDF reader's shell (flow 4): the title bar and its items, More in the design's order, Share in one tap, the
/// iPhone's bottom bar and page pill, and the opening states (a damaged file, a password).
final class PDFReaderUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-lumen.fresh"]
        app.launchArguments += ["-demo.coreGaps"] + extra
        app.launchArguments += UITestLaunch.fresh()
        // The one-time hint stays out of the way of what the tests tap.
        app.launchArguments += ["-pdf.readerHint.shown", "YES"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        return app
    }

    /// Opens the library's file whose name contains `name`, from All notes (both shells).
    @MainActor
    private func open(_ name: String, _ app: XCUIApplication) -> Bool {
        LibraryTestSteps.openFile(app, named: name)
    }

    @MainActor
    private func openMechanics(_ app: XCUIApplication) throws {
        XCTAssertTrue(open("Mechanics", app), "the PDF is not in the library")
        let opened = app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20)
        if !opened, app.descendants(matching: .any)["pdf.damaged"].exists {
            throw XCTSkip("this build has no PDF engine (apple/scripts/fetch-pdfium.sh, then generate.sh)")
        }
        XCTAssertTrue(opened, "PDF not opened")
    }

    /// The reader in its iPhone layout: below 560 pt wide (A4-1). Not the device: the open Duo is a phone whose
    /// reader spans both halves in the iPad layout (r20b Duo open).
    @MainActor
    private func isPhone(_ app: XCUIApplication) -> Bool {
        app.windows.firstMatch.frame.width < 560
    }

    /// P2: Undo and Redo are in the bar only while Annotate is on (iPad), and first in More on iPhone.
    @MainActor
    func testUndoShowsOnlyWhileAnnotating() throws {
        let app = launch()
        try openMechanics(app)
        let undo = app.buttons["pdf.undo"].firstMatch
        let annotate = app.buttons["pdf.annotate"].firstMatch
        XCTAssertTrue(annotate.waitForExistence(timeout: 5), "no Annotate")
        XCTAssertFalse(undo.exists, "Undo shows while reading")
        annotate.tap()
        if isPhone(app) {
            app.buttons["pdf.more"].firstMatch.tap()
            XCTAssertTrue(app.buttons["Undo"].firstMatch.waitForExistence(timeout: 5), "no Undo in More while annotating")
            XCTAssertTrue(app.buttons["Redo"].firstMatch.exists, "no Redo in More while annotating")
            // Closes the menu (a finger does not write while Draw with finger is off).
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
        } else {
            XCTAssertTrue(undo.waitForExistence(timeout: 5), "no Undo while annotating")
            XCTAssertTrue(app.buttons["pdf.redo"].firstMatch.exists, "no Redo while annotating")
        }
        annotate.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 5), "Undo stays after Annotate goes off")
    }

    /// P3: Share hands a copy to the share sheet in one tap.
    @MainActor
    func testShareHandsAFlattenedCopy() throws {
        let app = launch()
        try openMechanics(app)
        var share = app.buttons["pdf.share"].firstMatch
        if !share.waitForExistence(timeout: 3) {
            // Below 780 pt Share is in More.
            app.buttons["pdf.more"].firstMatch.tap()
            share = app.buttons["pdf.more.share"].firstMatch
        }
        XCTAssertTrue(share.waitForExistence(timeout: 5), "no Share")
        share.tap()
        // Since flow 13 Share is a menu (Share, Copy link to this item, Export this page…, Export…): its Share row
        // hands the flattened copy to the share sheet.
        let shareRow = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "Share", "pdf.share")).firstMatch
        if shareRow.waitForExistence(timeout: 3) { shareRow.tap() }
        let sheet = app.otherElements["ActivityListView"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "the share sheet did not open")
    }

    /// More in the design's words and order, Document info last before Draw with finger.
    @MainActor
    func testMoreFollowsTheDesign() throws {
        let app = launch()
        try openMechanics(app)
        app.buttons["pdf.more"].firstMatch.tap()
        let goTo = app.buttons["pdf.more.goToPage"].firstMatch
        XCTAssertTrue(goTo.waitForExistence(timeout: 5), "no Go to page…")
        XCTAssertEqual(goTo.label, "Go to page…")
        let export = app.buttons["pdf.more.export"].firstMatch
        let info = app.buttons["pdf.more.info"].firstMatch
        let finger = app.buttons.matching(NSPredicate(format: "label == %@", "Draw with finger")).firstMatch
        XCTAssertEqual(export.label, "Export as PDF…")
        XCTAssertTrue(info.exists, "no Document info")
        XCTAssertTrue(finger.exists, "no Draw with finger")
        XCTAssertLessThan(goTo.frame.minY, export.frame.minY)
        XCTAssertLessThan(export.frame.minY, info.frame.minY)
        XCTAssertLessThan(info.frame.minY, finger.frame.minY)
        if isPhone(app) {
            XCTAssertFalse(app.buttons["pdf.more.split"].exists, "Note side by side on iPhone")
            XCTAssertFalse(app.buttons["pdf.more.margin"].exists, "Extra margin on iPhone")
        } else {
            let split = app.buttons["pdf.more.split"].firstMatch
            let margin = app.buttons["pdf.more.margin"].firstMatch
            XCTAssertEqual(margin.label, "Extra margin…")
            XCTAssertLessThan(goTo.frame.minY, split.frame.minY)
            XCTAssertLessThan(split.frame.minY, margin.frame.minY)
            XCTAssertLessThan(margin.frame.minY, export.frame.minY)
        }
        info.tap()
        XCTAssertTrue(app.descendants(matching: .any)["pdf.info.pages"].firstMatch.waitForExistence(timeout: 5), "Document info has no pages")
        XCTAssertTrue(app.descendants(matching: .any)["pdf.info.file"].firstMatch.exists, "Document info has no file")
        app.buttons["pdf.info.done"].firstMatch.tap()
    }

    /// The iPhone reader: Contents and pages, Annotate, Bookmark and Share in the bottom bar, the page pill over the
    /// page, which opens the contents.
    @MainActor
    func testTheIPhoneReaderHasTheBottomBarAndThePagePill() throws {
        let app = launch()
        try XCTSkipIf(!isPhone(app), "the iPhone layout is checked where the reader has it")
        try openMechanics(app)
        let title = app.descendants(matching: .any)["pdf.title"].firstMatch
        for id in ["pdf.sidebar", "pdf.annotate", "pdf.bookmark", "pdf.share"] {
            let button = app.buttons[id].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5), "\(id) missing")
            XCTAssertGreaterThan(button.frame.minY, title.frame.maxY + 200, "\(id) is not in the bottom bar")
        }
        XCTAssertTrue(app.buttons["pdf.search"].firstMatch.exists, "no Search in the title bar")
        let pill = app.buttons["pdf.pagePill"].firstMatch
        XCTAssertTrue(pill.waitForExistence(timeout: 5), "no page pill")
        pill.tap()
        XCTAssertTrue(app.buttons["Done"].firstMatch.waitForExistence(timeout: 5), "the page pill did not open the contents")
    }

    /// The file name is public. The PDF view, metadata and rendered previews
    /// must stay out of the accessibility tree until the password succeeds.
    @MainActor
    func testLockedLumenPDFExposesOnlyItsFileNameAndPrompt() {
        let app = launch(["-demo.readerStates", "-lumen.pdf", "-lumen.shell"])
        XCTAssertTrue(open("Exam 2025", app))
        let field = app.secureTextFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        let elements = app.descendants(matching: .any)
        let file = elements["pdf.state.title"].firstMatch
        XCTAssertEqual(file.label, "Exam 2025.pdf")
        let privateContent = NSPredicate(format: "identifier IN %@ OR identifier BEGINSWITH %@", [
            "pdf.title", "pdf.pages", "pdf.view", "pdf.strip", "pdf.pagePill", "pdf.pageNumber",
            "pdf.sidebar", "pdf.inspector", "pdf.scrubber", "pdf.more.info", "pdf.annotated.results"
        ], "pdf.thumbnail.")
        XCTAssertFalse(elements.matching(privateContent).firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label == %@ OR label == %@", "Exam 2025", "Page 1 of 1")).firstMatch.exists)
        field.tap()
        field.typeText("wrong")
        app.buttons["pdf.password.open"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["That password didn't work. Check caps lock and try again."].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(elements.matching(privateContent).firstMatch.exists)
        XCTAssertEqual(file.label, "Exam 2025.pdf")
    }

    /// A wrong password clears the field and says what to check; Open waits for new typing.
    @MainActor
    func testAWrongPasswordClearsTheFieldAndSaysWhatToCheck() throws {
        let app = launch(["-demo.readerStates"])
        XCTAssertTrue(open("Exam 2025", app), "the locked PDF is not in the library")
        let field = app.secureTextFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        XCTAssertFalse(app.descendants(matching: .any)["pdf.password.remember"].exists)
        field.tap()
        field.typeText("unsent")
        app.buttons["pdf.password.cancel"].firstMatch.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertTrue(open("Exam 2025", app))
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        let openButton = app.buttons["pdf.password.open"].firstMatch
        XCTAssertFalse(openButton.isEnabled, "Open works without a password")
        field.tap()
        field.typeText("wrong")
        openButton.tap()
        XCTAssertTrue(app.staticTexts["That password didn't work. Check caps lock and try again."].firstMatch.waitForExistence(timeout: 5),
                      "no words on what to check")
        XCTAssertFalse(openButton.isEnabled, "Open works before typing again")
        field.typeText("inkstead")
        openButton.tap()
        XCTAssertTrue(app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 10), "the right password did not open it")
    }

    /// A damaged file says which file and offers Try again and Close.
    @MainActor
    func testADamagedFileOffersTryAgain() throws {
        let app = launch(["-demo.readerStates"])
        try XCTSkipUnless(open("Lecture 4", app), "the library did not take the damaged file")
        let card = app.descendants(matching: .any)["pdf.damaged"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20), "no damaged-file card")
        XCTAssertTrue(app.staticTexts["Lecture 4.pdf can't be opened"].firstMatch.exists, "the card does not name the file")
        let again = app.buttons["pdf.tryAgain"].firstMatch
        XCTAssertTrue(again.exists, "no Try again")
        again.tap()
        XCTAssertTrue(card.waitForExistence(timeout: 20), "Try again did not open it again")
        app.buttons["pdf.state.close"].firstMatch.tap()
        XCTAssertFalse(card.waitForExistence(timeout: 3), "Close did not close it")
    }
}
