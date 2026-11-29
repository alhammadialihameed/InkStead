// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The owner's kept rows built in PDF and ePub (flow 4): Export as PDF's Pages, File name and Protect with a password,
/// and the web page sheet's Also save as a Markdown note.
final class KeptDocumentsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// Pages › Range… and File name: two pages saved under the typed name.
    @MainActor
    func testARangeIsExportedUnderItsName() throws {
        let app = launch()
        try openMechanics(app)
        openExport(app)
        tap(app.buttons.matching(NSPredicate(format: "label == %@", "Range…")).firstMatch, "no Range… in Pages")
        type(app, "export.range", "1-2")
        type(app, "export.fileName", "Mechanics pages")
        tap(app.buttons["export.save"], "no Export")
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: "Mechanics pages"), "the export is not in the library")
        let number = app.descendants(matching: .any)["pdf.pageNumber"].firstMatch
        XCTAssertTrue(number.waitForExistence(timeout: 20), "the export did not open")
        XCTAssertTrue(number.label.hasSuffix(" 2"), "not two pages: \(number.label)")
    }

    /// Protect with a password: the export asks for its password when it opens.
    @MainActor
    func testAProtectedExportAsksForItsPassword() throws {
        let app = launch()
        try openMechanics(app)
        openExport(app)
        let protect = app.descendants(matching: .any)["export.protect"].firstMatch
        XCTAssertTrue(protect.waitForExistence(timeout: 5), "no Protect with a password")
        protect.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        type(app, "export.password", "pendulum")
        type(app, "export.fileName", "Mechanics locked")
        tap(app.buttons["export.save"], "no Export")
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: "Mechanics locked"), "the export is not in the library")
        XCTAssertTrue(app.descendants(matching: .any)["pdf.password"].firstMatch.waitForExistence(timeout: 20),
                      "the protected export opened without its password")
    }

    /// Web page: with Save as PDF, Also save as a Markdown note can be switched on; with Save as note it is not offered.
    @MainActor
    func testAWebPageCanAlsoBeSavedAsANote() throws {
        let app = launch()
        LibraryTestSteps.showAllNotes(app)
        LibraryTestSteps.newItem(app, "new.webPage").tap()
        let pdf = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Save as PDF")).firstMatch
        tap(pdf, "no Save as PDF")
        let also = app.descendants(matching: .any)["web.alsoNote"].firstMatch
        XCTAssertTrue(also.waitForExistence(timeout: 5), "no Also save as a Markdown note with Save as PDF")
        if (also.value as? String) != "1" { also.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap() }
        XCTAssertTrue(waitUntil { (also.value as? String) == "1" }, "the switch did not turn on")
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Save as note")).firstMatch, "no Save as note")
        XCTAssertTrue(waitUntil { !also.exists }, "Also save as a Markdown note shows with Save as note")
    }

    // MARK: Steps

    @MainActor
    private func launch() -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.coreGaps", "-pdf.readerHint.shown", "YES", "-web.alsoNote", "NO"] + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 15) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "the library did not show")
        return app
    }

    @MainActor
    private func openMechanics(_ app: XCUIApplication) throws {
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: "Mechanics"), "the PDF is not in the library")
        XCTAssertTrue(app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20), "the PDF did not open")
        if app.descendants(matching: .any)["pdf.damaged"].exists { throw XCTSkip("this build has no PDF engine") }
    }

    @MainActor
    private func openExport(_ app: XCUIApplication) {
        tap(app.buttons["pdf.more"], "no More in the reader")
        tap(app.buttons["pdf.more.export"], "no Export as PDF…")
        XCTAssertTrue(app.buttons["export.save"].firstMatch.waitForExistence(timeout: 5), "the export sheet did not open")
    }

    /// Types into the text field `id` (a text or a secure field).
    @MainActor
    private func type(_ app: XCUIApplication, _ id: String, _ text: String) {
        let field = app.descendants(matching: .any)[id].firstMatch
        for _ in 0..<3 where !(field.exists && field.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no \(id)")
        field.tap()
        app.typeText(text)
    }

    @MainActor
    private func tap(_ element: XCUIElement, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element.firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 10), message, file: file, line: line)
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
}
