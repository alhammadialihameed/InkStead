// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 10's kept rows (owner-kept-rows.md) on an iPad and an iPhone, with the sample pages (the simulator has no
/// document camera): the languages one scan is read in, Pick another folder after a failed save, and Resume now when
/// recognition waits for the battery.
final class ScanKeptRowsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    private func launch(_ arguments: [String] = []) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed", "-scan.samples"] + arguments + UITestLaunch.fresh(language: "en")
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")
        return app
    }

    /// New › Scan, then Save on the review: the save sheet.
    @MainActor
    private func openSaveSheet(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let new = app.buttons["library.new"].firstMatch
        if !PhoneLibrary.usesTabletShell(app), !new.waitForExistence(timeout: 2) {
            PhoneLibrary.showNotes(app, file: file, line: line)
            app.buttons["notes.allNotes"].firstMatch.tap()
            XCTAssertTrue(new.waitForExistence(timeout: 10), "no New in All notes", file: file, line: line)
        }
        LibraryTestSteps.newItem(app, "new.scan", file: file, line: line).tap()
        let save = app.buttons["scan.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 20), "Review scan not shown", file: file, line: line)
        save.tap()
        XCTAssertTrue(app.buttons["scan.save.go"].firstMatch.waitForExistence(timeout: 5), "save sheet not shown", file: file, line: line)
    }

    /// Save A1's Languages: Automatic first, then the recognizer's languages; two picked show on the button.
    @MainActor
    func testScanLanguagesPicksSeveral() {
        let app = launch()
        openSaveSheet(app)
        let languages = app.buttons["scan.save.languages"].firstMatch
        XCTAssertTrue(languages.waitForExistence(timeout: 5), "no Languages in the save sheet")
        XCTAssertTrue(languages.label.contains("Automatic"), languages.label)
        languages.tap()
        let automatic = app.buttons["scan.languages.automatic"].firstMatch
        XCTAssertTrue(automatic.waitForExistence(timeout: 5), "the languages sheet is not shown")
        XCTAssertTrue(automatic.isSelected, "Automatic is not the first choice")
        let french = app.buttons["scan.languages.fr-FR"].firstMatch
        let german = app.buttons["scan.languages.de-DE"].firstMatch
        XCTAssertTrue(french.waitForExistence(timeout: 5), "French is not offered")
        french.tap()
        german.tap()
        XCTAssertTrue(french.isSelected && german.isSelected, "both languages are not picked")
        XCTAssertFalse(automatic.isSelected, "Automatic stays picked with languages chosen")
        app.buttons["scan.languages.done"].firstMatch.tap()
        XCTAssertTrue(languages.waitForExistence(timeout: 5))
        XCTAssertTrue(languages.label.contains("French") && languages.label.contains("German"), languages.label)
    }

    /// Saving failed: the error offers Pick another folder; a folder picked there saves the scan, and the PDF opens.
    @MainActor
    func testSavingFailedPicksAnotherFolder() {
        let app = launch(["-scan.failFirstSave"])
        openSaveSheet(app)
        app.buttons["scan.save.go"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["scan.save.error"].firstMatch.waitForExistence(timeout: 10), "no save error")
        let pick = app.buttons["scan.save.pickFolder"].firstMatch
        XCTAssertTrue(pick.waitForExistence(timeout: 5), "no Pick another folder with the error")
        pick.tap()
        let rows = app.buttons.matching(identifier: "scan.save.pickFolder.row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5), "the folder picker lists no folders")
        // Another folder than the one that failed when the sample library has one.
        rows.element(boundBy: rows.count > 1 ? 1 : 0).tap()
        XCTAssertTrue(app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20),
                      "the scan was not saved in the folder picked")
    }

    /// Recognition paused on low battery: the bar says so; Resume now reads the pages anyway.
    @MainActor
    func testLowBatteryPauseResumesNow() {
        let app = launch(["-scan.lowBattery"])
        openSaveSheet(app)
        // Recognize text is on by default: the saved PDF starts recognizing at once, and waits for the battery.
        app.buttons["scan.save.go"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20), "PDF not opened")
        let resumeNow = app.buttons["scan.ocr.resumeNow"].firstMatch
        XCTAssertTrue(resumeNow.waitForExistence(timeout: 10), "no Resume now while the battery is low")
        XCTAssertTrue(app.staticTexts["Recognition paused to save battery"].firstMatch.exists, "the pause is not said")
        resumeNow.tap()
        XCTAssertTrue(resumeNow.waitForNonExistence(timeout: 10), "Resume now did not go on recognizing")
        let done = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Text recognized on")).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 90) || !app.buttons["scan.ocr.resumeNow"].firstMatch.exists,
                      "recognition stopped again on the low battery")
    }
}
