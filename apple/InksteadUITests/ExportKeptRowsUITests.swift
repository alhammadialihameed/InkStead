// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 13's kept rows (owner-kept-rows.md, Export and Other) on an iPad and an iPhone: the notebook's export sheet
/// (Choose pages…, Include: Hidden layers, Format: Images), Make a copy in a note's version history, Move to… after a
/// quick capture, Copy details on an error and the icon's quick actions; Copy link, the inkstead://open link, Export
/// this page…, the failed export list and Picture in Picture.
final class ExportKeptRowsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed"] + extra + UITestLaunch.fresh(language: "en")
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")
        return app
    }

    // MARK: Export

    /// Choose pages… lists the pages with the current one ticked; a PDF of the chosen pages is made and offered.
    @MainActor
    func testChoosePagesMakesAPDFOfThePickedPages() {
        let app = launch()
        PhoneLibrary.openNotebook(app)
        openExport(app)
        choosePages(app)
        let page = app.descendants(matching: .any).matching(identifier: "export.page").firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 5), "Choose pages… lists no pages")
        XCTAssertTrue(app.descendants(matching: .any)["export.pageCount"].firstMatch.label.hasPrefix("1 of"),
                      "the current page is not the one chosen")
        let make = app.buttons["export.make"].firstMatch
        XCTAssertTrue(make.isEnabled, "Make PDF is off with a page chosen")
        make.tap()
        XCTAssertTrue(app.descendants(matching: .any)["export.share"].firstMatch.waitForExistence(timeout: 30),
                      "no Share PDF after Make PDF")
    }

    /// Include: Hidden layers is offered only when the notebook has a hidden layer; on, the hidden layers join the
    /// Layers list.
    @MainActor
    func testHiddenLayersSwitchAddsTheHiddenLayers() throws {
        let app = launch()
        PhoneLibrary.openNotebook(app)
        openExport(app)
        let hidden = app.switches["export.hiddenLayers"].firstMatch
        try XCTSkipUnless(hidden.waitForExistence(timeout: 3), "the sample notebook has no hidden layer")
        let layersBefore = app.switches.count
        hidden.tap()
        XCTAssertGreaterThan(app.switches.count, layersBefore, "Hidden layers on added no layer to the list")
        XCTAssertTrue(app.buttons["export.make"].firstMatch.isEnabled, "Make PDF is off with Hidden layers on")
    }

    /// Format: Images makes one PNG per chosen page from the library's export and offers them.
    @MainActor
    func testImagesFormatMakesPNGs() throws {
        let app = launch()
        PhoneLibrary.openNotebook(app)
        openExport(app)
        let images = app.buttons["Images (one PNG per page)"].firstMatch
        try XCTSkipUnless(images.waitForExistence(timeout: 5), "no Images format here (no library export)")
        images.tap()
        XCTAssertTrue(app.staticTexts["Export as images"].firstMatch.waitForExistence(timeout: 5), "the sheet is not on Images")
        app.buttons["export.make"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["export.share"].firstMatch.waitForExistence(timeout: 60),
                      "no Share images after Make images")
    }

    // MARK: Other

    /// A note's version: More › Make a copy saves it as a new note next to the original.
    @MainActor
    func testVersionMakeACopy() {
        let app = launch(["-markdown.editorMode", "advanced"])
        LibraryTestSteps.showAllNotes(app)
        LibraryTestSteps.newItem(app, "new.note").tap()
        let text = app.textViews["markdown.text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 10), "the note did not open")
        text.tap()
        app.typeText("Copy row note\n\nThe first version.")
        // Closing the note saves a version.
        app.buttons["markdown.back"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 2)
        LibraryTestSteps.showAllNotes(app)
        let note = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "library.note", "Copy row note")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 10), "the note is not in All notes")
        note.tap()
        XCTAssertTrue(text.waitForExistence(timeout: 10), "the note did not open again")

        app.buttons["markdown.more"].firstMatch.tap()
        let history = app.buttons["markdown.history"].firstMatch
        for _ in 0..<4 where !(history.waitForExistence(timeout: 1) && history.isHittable) {
            let menu = app.collectionViews.containing(NSPredicate(format: "identifier BEGINSWITH 'markdown.'")).firstMatch
            guard menu.exists else { break }
            menu.swipeUp(velocity: .fast)
        }
        XCTAssertTrue(history.isHittable, "no Version history in More")
        history.tap()
        let row = app.descendants(matching: .any).matching(identifier: "history.version").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), "no version in the history")
        row.tap()
        let more = app.descendants(matching: .any)["history.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "no More in the version's preview")
        more.tap()
        let copy = app.buttons["history.makeCopy"].firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 5), "no Make a copy in the version's More")
        copy.tap()
        XCTAssertTrue(app.staticTexts["Copy made"].firstMatch.waitForExistence(timeout: 10), "Make a copy made nothing")
    }

    /// A quick capture opens with a toast that offers Move to…, which shows the folder picker.
    @MainActor
    func testQuickCaptureOffersMoveTo() {
        let app = launch()
        guard let url = URL(string: "inkstead://capture?kind=note&via=test") else { return XCTFail("bad link") }
        app.open(url)
        XCTAssertTrue(app.buttons["markdown.back"].firstMatch.waitForExistence(timeout: 15), "the capture did not open")
        let moveTo = app.buttons["toast.action"].firstMatch
        XCTAssertTrue(moveTo.waitForExistence(timeout: 5), "no Move to… after the capture")
        XCTAssertEqual(moveTo.label, "Move to…")
        moveTo.tap()
        XCTAssertTrue(app.buttons["move.folder"].firstMatch.waitForExistence(timeout: 10), "Move to… shows no folders")
    }

    /// An error's alert has Copy details beside OK; it copies and closes the alert.
    @MainActor
    func testErrorCopyDetails() {
        let app = launch(["-test.storeError", "Kept rows test error"])
        XCTAssertTrue(app.staticTexts["Kept rows test error"].firstMatch.waitForExistence(timeout: 15), "no error shown")
        let copy = app.buttons["Copy details"].firstMatch
        XCTAssertTrue(copy.exists, "no Copy details on the error")
        copy.tap()
        XCTAssertFalse(app.staticTexts["Kept rows test error"].firstMatch.waitForExistence(timeout: 3),
                       "the error stayed after Copy details")
    }

    /// The icon's New voice note opens the voice notes, ready to record.
    @MainActor
    func testIconActionNewVoiceNote() throws {
        let app = launch()
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let icon = springboard.icons["Inkstead"].firstMatch
        try XCTSkipUnless(icon.waitForExistence(timeout: 5) && icon.isHittable, "the app's icon is not on this home screen page")
        icon.press(forDuration: 1.5)
        let handwritten = springboard.buttons["New handwritten note"].firstMatch
        let voice = springboard.buttons["New voice note"].firstMatch
        XCTAssertTrue(voice.waitForExistence(timeout: 5), "no New voice note on the icon")
        XCTAssertTrue(handwritten.exists, "no New handwritten note on the icon")
        voice.tap()
        let micAlert = springboard.alerts.buttons["Allow"].firstMatch
        if micAlert.waitForExistence(timeout: 3) { micAlert.tap() }
        let voiceScreen = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier IN %@", ["voice.speechSettings", "voice.live", "voice.cancel"])).firstMatch
        XCTAssertTrue(voiceScreen.waitForExistence(timeout: 15), "New voice note did not open the voice notes")
    }

    // MARK: Share menu, failed list, Picture in Picture

    /// Notebook More › Copy link puts the page's link on the pasteboard and says "Link copied".
    @MainActor
    func testNotebookCopyLink() {
        let app = launch()
        PhoneLibrary.openNotebook(app)
        tapMoreRow(app, "editor.copyLink")
        XCTAssertTrue(app.staticTexts["Link copied"].firstMatch.waitForExistence(timeout: 5), "no Link copied toast")
    }

    /// A note's More › Copy link says "Link copied".
    @MainActor
    func testNoteCopyLink() {
        let app = launch(["-markdown.editorMode", "advanced"])
        LibraryTestSteps.showAllNotes(app)
        LibraryTestSteps.newItem(app, "new.note").tap()
        XCTAssertTrue(app.textViews["markdown.text"].firstMatch.waitForExistence(timeout: 10), "the note did not open")
        app.buttons["markdown.more"].firstMatch.tap()
        let copy = app.buttons["markdown.copyLink"].firstMatch
        for _ in 0..<4 where !(copy.waitForExistence(timeout: 1) && copy.isHittable) {
            let menu = app.collectionViews.containing(NSPredicate(format: "identifier BEGINSWITH 'markdown.'")).firstMatch
            guard menu.exists else { break }
            menu.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(copy.isHittable, "no Copy link in the note's More")
        copy.tap()
        XCTAssertTrue(app.staticTexts["Link copied"].firstMatch.waitForExistence(timeout: 5), "no Link copied toast")
    }

    /// `inkstead://open?path=` opens the item from outside the app.
    @MainActor
    func testOpenLinkOpensANote() {
        let app = launch()
        guard let url = URL(string: "inkstead://open?path=Flashcards/Oscillations.md") else { return XCTFail("bad link") }
        app.open(url)
        XCTAssertTrue(app.textViews["markdown.text"].firstMatch.waitForExistence(timeout: 15) ||
                      app.descendants(matching: .any)["markdown.reading"].firstMatch.exists,
                      "the link did not open the note")
    }

    /// A link to an item that has gone says so instead of opening something else.
    @MainActor
    func testOpenLinkToAMissingItem() {
        let app = launch()
        guard let url = URL(string: "inkstead://open?path=Gone%2FNot%20here.md") else { return XCTFail("bad link") }
        app.open(url)
        XCTAssertTrue(app.staticTexts["This item is no longer in the library"].firstMatch.waitForExistence(timeout: 10),
                      "no message for a link to a missing item")
    }

    /// Notebook More › Export this page… opens the export sheet on This page.
    @MainActor
    func testExportThisPage() {
        let app = launch()
        PhoneLibrary.openNotebook(app)
        tapMoreRow(app, "editor.exportPage")
        XCTAssertTrue(app.buttons["export.make"].firstMatch.waitForExistence(timeout: 10), "the export sheet did not open")
        let pages = app.descendants(matching: .any).matching(identifier: "export.pages").firstMatch
        XCTAssertTrue(pages.waitForExistence(timeout: 5), "no Pages choice")
        let shown = "\(pages.label) \(pages.value as? String ?? "")"
        XCTAssertTrue(shown.contains("This page"), "the sheet did not start on This page: \(shown)")
    }

    /// A failed export: "1 item failed" with View list; the list has the item and Try these again clears it.
    @MainActor
    func testFailedExportViewListAndTryAgain() {
        let app = launch(["-test.failedExport", "Kept rows notebook"])
        let viewList = app.buttons["toast.action"].firstMatch
        XCTAssertTrue(viewList.waitForExistence(timeout: 15), "no View list after a failed export")
        XCTAssertEqual(viewList.label, "View list")
        XCTAssertTrue(app.staticTexts["1 item failed"].firstMatch.exists, "the toast does not say 1 item failed")
        viewList.tap()
        let item = app.descendants(matching: .any).matching(identifier: "failedBatch.item").firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10), "the list shows no failed item")
        XCTAssertTrue(item.label.contains("Kept rows notebook"), "the item has no name")
        XCTAssertTrue(app.buttons["failedBatch.copyDetails"].firstMatch.exists, "no Copy details in the list")
        app.buttons["failedBatch.retry"].firstMatch.tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: item)
        wait(for: [gone], timeout: 10)
    }

    /// Picture in Picture shows only while a video plays on the page: none on the sample notebook, which has no video.
    /// Starting it needs a video playing on a device with Picture in Picture (checked by hand on an iPad).
    @MainActor
    func testPictureInPictureHiddenWithoutAVideo() {
        let app = launch()
        PhoneLibrary.openNotebook(app)
        XCTAssertTrue(app.descendants(matching: .any)["editor.more"].firstMatch.waitForExistence(timeout: 10), "the notebook did not open")
        XCTAssertFalse(app.buttons["video.pip"].firstMatch.exists, "Picture in Picture shows with no video playing")
    }

    // MARK: Steps

    /// The editor's More, then the row `id`.
    @MainActor
    private func tapMoreRow(_ app: XCUIApplication, _ id: String) {
        let more = app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "no More in the editor")
        more.tap()
        let menu = app.descendants(matching: .any).matching(identifier: "editor.moreMenu").firstMatch
        let row = app.buttons[id].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "More did not open")
        var tries = 0
        while !row.isHittable, tries < 8, menu.exists {
            menu.swipeUp(velocity: .slow)
            tries += 1
        }
        XCTAssertTrue(row.isHittable, "no \(id) in More")
        row.tap()
    }

    /// The editor's More › Export….
    @MainActor
    private func openExport(_ app: XCUIApplication) {
        let more = app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "no More in the editor")
        more.tap()
        let menu = app.descendants(matching: .any).matching(identifier: "editor.moreMenu").firstMatch
        let export = app.buttons["editor.exportPDF"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "More did not open")
        var tries = 0
        while !export.isHittable, tries < 8, menu.exists {
            menu.swipeUp(velocity: .slow)
            tries += 1
        }
        XCTAssertTrue(export.isHittable, "no Export… in More")
        export.tap()
        XCTAssertTrue(app.buttons["export.make"].firstMatch.waitForExistence(timeout: 10), "the export sheet did not open")
    }

    /// Pages › Choose pages….
    @MainActor
    private func choosePages(_ app: XCUIApplication) {
        let pages = app.descendants(matching: .any).matching(identifier: "export.pages").firstMatch
        XCTAssertTrue(pages.waitForExistence(timeout: 5), "no Pages choice")
        pages.tap()
        let choose = app.buttons["Choose pages…"].firstMatch
        XCTAssertTrue(choose.waitForExistence(timeout: 5), "no Choose pages… in Pages")
        choose.tap()
    }
}
