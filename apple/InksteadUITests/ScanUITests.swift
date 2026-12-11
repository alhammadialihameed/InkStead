// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 10 on the iPad: New › Scan with sample pages (the simulator has no
/// document camera), Review scan (move, rotate, filter, crop, delete), Save
/// scan as a new PDF, and the PDF opening with its text being recognized.
final class ScanUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testReviewSaveAndRecognizeAScan() throws {
        // The page strip (move, pick a page) is the iPad's review; the iPhone's review has none yet (scan to-do 1:
        // the page strip with an Add tile), so there is no scan.thumb to tap (r13 iPhone).
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .phone, "the iPhone's review has no page strip yet")
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += ["-scan.samples"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")

        // New › More › Scan document (decision 3).
        newScan(app)

        // Review scan: three pages, each with its edges found.
        let save = app.buttons["scan.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 20), "Review scan not shown")
        XCTAssertEqual(save.label, "Save 3 pages")
        let pill = app.descendants(matching: .any)["scan.pill"].firstMatch
        XCTAssertTrue(pill.waitForExistence(timeout: 5))
        XCTAssertTrue(pill.label.contains("Edges found on their own"), pill.label)
        XCTAssertTrue(app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "3 pages")).firstMatch.exists, "review line")

        // Page 2 moves up: it is page 1 now ("Results").
        app.buttons["scan.thumb.2"].firstMatch.tap()
        let up = app.buttons["scan.thumb.up"].firstMatch
        XCTAssertTrue(up.waitForExistence(timeout: 5), "no Move up")
        up.tap()
        XCTAssertTrue(app.buttons["scan.thumb.1"].firstMatch.isSelected, "moved page not selected")
        try capture("review", app)

        // Greyscale, then the crop: Whole photo, Done. ("Results" stays upright: the sample pages are upright, and a
        // page turned sideways here is read through the sideways pass, which ScanTests covers.)
        app.buttons["scan.filter.greyscale"].firstMatch.tap()
        XCTAssertTrue(app.buttons["scan.filter.greyscale"].firstMatch.isSelected)
        app.buttons["scan.crop"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["scan.corner.0"].firstMatch.waitForExistence(timeout: 5), "crop corners not shown")
        try capture("crop", app)
        app.buttons["scan.crop.whole"].firstMatch.tap()
        app.buttons["scan.crop.done"].firstMatch.tap()
        XCTAssertTrue(pill.label.contains("Whole photo"), pill.label)

        // Rotate the last page, then delete it.
        app.buttons["scan.thumb.3"].firstMatch.tap()
        app.buttons["scan.rotate"].firstMatch.tap()
        app.buttons["scan.delete"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Save 2 pages"].waitForExistence(timeout: 5), "page not deleted")
        // Every change to the pages can be undone from its toast (flow 10).
        let undo = app.buttons["toast.action"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 3), "no Undo after the delete")
        undo.tap()
        XCTAssertTrue(app.buttons["Save 3 pages"].waitForExistence(timeout: 5), "Undo didn't bring the page back")
        app.buttons["scan.delete"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Save 2 pages"].waitForExistence(timeout: 5), "page not deleted again")

        // Save scan: New PDF with Recognize text on.
        save.tap()
        let go = app.buttons["scan.save.go"].firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 5), "save sheet not shown")
        XCTAssertEqual(go.label, "Save PDF")
        XCTAssertTrue(app.descendants(matching: .any)["scan.save.path"].firstMatch.label.hasSuffix(".pdf"))
        XCTAssertTrue(app.staticTexts["About 10 s"].exists, "time estimate")
        try capture("save", app)
        go.tap()

        // The PDF opens and its text is recognized at once. The progress bar and the "Text recognized" toast
        // (4 s) can come and go before a wait for them starts (two pages read in a second or two), so they
        // are only captured when seen; what stays is the recognized text, which the reader's search finds.
        XCTAssertTrue(app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20), "PDF not opened")
        if app.descendants(matching: .any)["scan.ocr.progress"].firstMatch.exists { try capture("recognizing", app) }
        let done = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Text recognized on 2 pages")).firstMatch
        if done.exists { try capture("recognized", app) }

        // The recognized text is found in the reader: the count fills in as the pages are read (the reader
        // searches again after each page).
        app.buttons["pdf.search"].firstMatch.tap()
        let field = app.searchFields["pdf.search.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Results")
        // "Results" on page 1 and "the results" on page 2, read from the scan.
        XCTAssertTrue(app.staticTexts["2 results"].firstMatch.waitForExistence(timeout: 150), "text not recognized: the scan's words are not found")
        try capture("search", app)
    }

    /// Result A1 and A3: a scan saved without recognition offers it in a
    /// bar; once recognized, a long press on a line selects it.
    @MainActor
    func testScanBarOffersRecognitionAndALineSelects() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += ["-scan.samples"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")
        newScan(app)
        let save = app.buttons["scan.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 20), "Review scan not shown")
        save.tap()
        let recognize = app.switches["scan.save.recognize"].firstMatch
        XCTAssertTrue(recognize.waitForExistence(timeout: 5), "save sheet not shown")
        // Notebook pages: the button names the choice.
        app.buttons["scan.save.notebook"].firstMatch.tap()
        XCTAssertEqual(app.buttons["scan.save.go"].firstMatch.label, "Create notebook")
        try capture("save-notebook", app)
        app.buttons["scan.save.pdf"].firstMatch.tap()
        recognize.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.5)).tap()
        XCTAssertEqual(recognize.value as? String, "0")
        app.buttons["scan.save.go"].firstMatch.tap()

        // The bar of Result A1, then Recognize.
        let ask = app.descendants(matching: .any)["scan.ocr.ask"].firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 20), "the scan bar is not shown")
        XCTAssertTrue(app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20), "PDF not opened")
        sleep(2)
        try capture("scan-bar", app)
        app.buttons["scan.ocr.recognize"].firstMatch.tap()
        let done = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Text recognized on 3 pages")).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 90), "text not recognized")

        // Long press on the first page's heading: the selection menu.
        let pages = app.descendants(matching: .any)["pdf.pages"].firstMatch
        pages.coordinate(withNormalizedOffset: CGVector(dx: 0.39, dy: 0.11)).press(forDuration: 1.0)
        XCTAssertTrue(app.descendants(matching: .any)["pdf.selectionBar"].firstMatch.waitForExistence(timeout: 5), "no selection menu")
        try capture("selected-line", app)
    }

    /// Capture A3: Scan in a notebook's Add page puts the scanned pages
    /// into it after the page that is open, the scan as their paper.
    @MainActor
    func testScanIntoANotebook() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += ["-scan.samples"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        if PhoneLibrary.usesTabletShell(app) {
            let notebook = app.buttons["library.notebook"].firstMatch
            XCTAssertTrue(notebook.waitForExistence(timeout: 15), "sample notebook not shown")
            notebook.tap()
        } else {
            // An iPhone opens on its Notes tab: the sample notebook is in All notes.
            PhoneLibrary.openNotebook(app)
        }
        let pageNumber = app.staticTexts["editor.pageNumber"].firstMatch
        XCTAssertTrue(pageNumber.waitForExistence(timeout: 10))
        let more = app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "More menu not found")
        more.tap()
        app.buttons["editor.addPage"].firstMatch.tap()
        let scan = app.buttons["template.scan"].firstMatch
        XCTAssertTrue(scan.waitForExistence(timeout: 5), "Scan not in Add page")
        scan.tap()

        let save = app.buttons["scan.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 20), "Review scan not shown")
        save.tap()
        let go = app.buttons["scan.save.go"].firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 5))
        XCTAssertEqual(go.label, "Add 3 pages to Welcome to Inkstead")
        try capture("save-into-notebook", app)
        go.tap()

        // The first scanned page opens: page 2 of 7.
        let shown = NSPredicate(format: "label CONTAINS %@", "2")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "3 pages added to Welcome to Inkstead")).firstMatch
            .waitForExistence(timeout: 20), "no toast")
        XCTAssertTrue(shown.evaluate(with: pageNumber), pageNumber.label)
        XCTAssertTrue(pageNumber.label.contains("7"), pageNumber.label)
        try capture("notebook-page", app)
    }

    /// Notebook pages with Recognize text on: the scans are read right after
    /// the save, their pages show the scans, and a printed word is found by
    /// the find bar and by search, which opens the page that carries it.
    @MainActor
    func testScannedNotebookPagesAreReadAndFound() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += ["-scan.samples"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")
        newScan(app)
        let save = app.buttons["scan.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 20), "Review scan not shown")
        save.tap()
        app.buttons["scan.save.notebook"].firstMatch.tap()
        let recognize = app.switches["scan.save.recognize"].firstMatch
        XCTAssertTrue(recognize.waitForExistence(timeout: 5), "Recognize text not offered for notebook pages")
        XCTAssertEqual(recognize.value as? String, "1")
        try capture("save-notebook-recognize", app)
        app.buttons["scan.save.go"].firstMatch.tap()

        // The notebook opens and says its text is being recognized, then done.
        XCTAssertTrue(app.staticTexts["editor.pageNumber"].firstMatch.waitForExistence(timeout: 20), "notebook not opened")
        let reading = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Recognizing text on 3 pages")).firstMatch
        if reading.waitForExistence(timeout: 10) { try capture("notebook-recognizing", app) }
        // The "Text recognized" toast lasts seconds and reading three pages took over two minutes on a busy
        // iPad simulator (the toast came after a 120 s wait), so the test waits for what stays: the find bar
        // below finding a printed word, which it does again when the reading ends.

        // The pages panel shows the scans.
        app.buttons["editor.pages"].firstMatch.tap()
        let firstPage = app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN %@", ["pages.row.1", "pages.page.1"])).firstMatch
        XCTAssertTrue(firstPage.waitForExistence(timeout: 5), "pages panel not shown")
        sleep(1)
        try capture("pages-panel", app)
        app.buttons["editor.pages"].firstMatch.tap()

        // The find bar finds a printed word.
        // Find in notebook is in More (Ali, 2026-11-26).
        app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch.tap()
        app.buttons["editor.find"].firstMatch.tap()
        // An InkSearchField since #727: a multi-line SwiftUI field with the search trait, so it is a text view or a
        // search field to XCUITest, not a text field.
        let field = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND (elementType == %d OR elementType == %d OR elementType == %d)", "find.field",
            XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue,
            XCUIElement.ElementType.searchField.rawValue
        )).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the find bar did not open")
        field.tap()
        field.typeText("pendulum")
        let position = app.staticTexts["find.position"].firstMatch
        XCTAssertTrue(position.waitForExistence(timeout: 240), "scanned pages not recognized: no match count")
        let done = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Text recognized on 3 scanned pages")).firstMatch
        if done.exists { try capture("notebook-recognized", app) }
        XCTAssertTrue(position.label.hasPrefix("1 of"), position.label)
        sleep(1)
        try capture("find-bar", app)
        app.buttons["find.done"].firstMatch.tap()

        // Search finds it as a scan, and opens its page.
        app.buttons["editor.back"].firstMatch.tap()
        sleep(1)
        try capture("library-tile", app)
        openSearch(app)
        let query = app.searchFields["search.field"].firstMatch
        XCTAssertTrue(query.waitForExistence(timeout: 5), "search field not found")
        query.tap()
        query.typeText("pendulum")
        let hit = app.buttons["search.hit.scan"].firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: 30), "the scanned word is not found from search")
        XCTAssertTrue(hit.label.contains("Scan, p."), hit.label)
        // The on-screen keyboard covers the results on an iPad without a hardware keyboard (iOS 26 simulator): its
        // own dismiss key, the last one on its bottom row, sends it away.
        let keyboard = app.keyboards.firstMatch
        if !hit.isHittable, keyboard.exists {
            let hide = keyboard.buttons["Hide keyboard"].firstMatch
            if hide.exists {
                hide.tap()
            } else {
                keyboard.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1)).withOffset(CGVector(dx: -40, dy: -30)).tap()
            }
            XCTAssertTrue(hit.wait(for: \.isHittable, toEqual: true, timeout: 5), "the hit stays under the keyboard")
        }
        try capture("search-hit", app)
        hit.tap()
        XCTAssertTrue(app.staticTexts["editor.pageNumber"].firstMatch.waitForExistence(timeout: 15), "the hit did not open the notebook")
        sleep(1)
        try capture("search-opened", app)
    }

    /// Notebook pages with Recognize text off: the background queue reads
    /// them later, search counts them meanwhile, and then finds the word.
    @MainActor
    func testPagesScannedWithoutRecognitionAreReadInTheBackground() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += ["-scan.samples"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")
        newScan(app)
        let save = app.buttons["scan.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 20), "Review scan not shown")
        save.tap()
        app.buttons["scan.save.notebook"].firstMatch.tap()
        let recognize = app.switches["scan.save.recognize"].firstMatch
        XCTAssertTrue(recognize.waitForExistence(timeout: 5))
        recognize.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.5)).tap()
        XCTAssertEqual(recognize.value as? String, "0")
        app.buttons["scan.save.go"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["editor.pageNumber"].firstMatch.waitForExistence(timeout: 20), "notebook not opened")
        app.buttons["editor.back"].firstMatch.tap()

        openSearch(app)
        let query = app.searchFields["search.field"].firstMatch
        XCTAssertTrue(query.waitForExistence(timeout: 5), "search field not found")
        query.tap()
        query.typeText("pendulum")
        let pending = app.descendants(matching: .any)["search.pending"].firstMatch
        if pending.waitForExistence(timeout: 20) { try capture("search-pending-scans", app) }
        let hit = app.buttons["search.hit.scan"].firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: 150), "the queue did not read the scanned pages")
        try capture("search-hit-background", app)
    }

    /// Right to left: Review scan and the save sheet in Arabic.
    @MainActor
    func testReviewAndSaveInArabic() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += ["-scan.samples"]
        app.launchArguments += UITestLaunch.fresh(language: "ar")
        UITestLaunch.silenceLogs(app)
        app.launch()
        // Started: Settings is on the first screen of both layouts (an iPhone opens on its Notes tab, without New).
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")
        newScan(app)
        let save = app.buttons["scan.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 20), "Review scan not shown")
        XCTAssertTrue(save.label.hasPrefix("احفظ"), save.label)
        try capture("review-ar", app)
        save.tap()
        let go = app.buttons["scan.save.go"].firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 5))
        XCTAssertEqual(go.label, "احفظ PDF")
        try capture("save-ar", app)
    }

    /// Result A4. Needs the camera turned off for the app first (the
    /// simulator's privacy settings), so it runs only when asked:
    /// TEST_RUNNER_SCAN_CAMERA_OFF=1.
    @MainActor
    func testCameraOffSaysSoWithAWayToSettings() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SCAN_CAMERA_OFF"] == "1", "camera access is not turned off")
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += ["-scan.samples"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")
        newScan(app)
        XCTAssertTrue(app.staticTexts["Camera access is off"].waitForExistence(timeout: 10), "camera off screen not shown")
        XCTAssertTrue(app.buttons["scan.denied.settings"].exists)
        XCTAssertTrue(app.buttons["scan.denied.import"].exists)
        try capture("camera-off", app)
        app.buttons["scan.denied.notNow"].tap()
        XCTAssertTrue(app.buttons["library.new"].firstMatch.waitForExistence(timeout: 5))
    }

    /// Search: the sidebar's row in the iPad layout; on an iPhone the Notes tab's Search button, back at the top of
    /// its stack (r13 iPhone: "Failed to tap sidebar.search").
    @MainActor
    private func openSearch(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        if PhoneLibrary.usesTabletShell(app) {
            let row = app.buttons["sidebar.search"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "library not shown", file: file, line: line)
            row.tap()
            return
        }
        let search = app.buttons["notes.search"].firstMatch
        for _ in 0..<3 where !search.waitForExistence(timeout: 2) {
            PhoneLibrary.back(app, file: file, line: line)
        }
        XCTAssertTrue(search.waitForExistence(timeout: 5), "no Search on the Notes tab", file: file, line: line)
        search.tap()
    }

    /// New › More › Scan document (decision 3). An iPhone opens on its Notes tab, where New isn't: All notes first
    /// (r12 iPhone: "Failed to tap library.new").
    @MainActor
    private func newScan(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let new = app.buttons["library.new"].firstMatch
        if !PhoneLibrary.usesTabletShell(app), !new.waitForExistence(timeout: 2) {
            PhoneLibrary.showNotes(app, file: file, line: line)
            app.buttons["notes.allNotes"].firstMatch.tap()
            XCTAssertTrue(new.waitForExistence(timeout: 10), "no New in All notes", file: file, line: line)
        }
        LibraryTestSteps.newItem(app, "new.scan", file: file, line: line).tap()
    }

    /// A screenshot kept with the results, for the review of the screens.
    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "scan-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
