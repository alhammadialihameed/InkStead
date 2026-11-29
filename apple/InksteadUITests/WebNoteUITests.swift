// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// DOC-16, "Save this web page" (design f4-m12): New › Web page opens the sheet with the address, Save as note and
/// Save as PDF, and Remember my choice; Save waits for a web address. Saving itself needs the network, which the tests
/// don't use: the core's tests cover the saved note.
final class WebNoteUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testNewWebPageAsksNoteOrPDF() {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        LibraryTestSteps.showAllNotes(app)
        LibraryTestSteps.newItem(app, "new.webPage").tap()

        XCTAssertTrue(app.staticTexts["Save this web page"].firstMatch.waitForExistence(timeout: 5), "the sheet did not open")
        let note = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Save as note")).firstMatch
        let pdf = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Save as PDF")).firstMatch
        XCTAssertTrue(note.exists, "no Save as note")
        XCTAssertTrue(pdf.exists, "no Save as PDF")
        XCTAssertTrue(note.isSelected, "Save as note is not the first choice")
        XCTAssertTrue(app.descendants(matching: .any)["web.remember"].firstMatch.exists, "no Remember my choice")

        // Save waits for a web address.
        let save = app.buttons["web.save"].firstMatch
        XCTAssertFalse(save.isEnabled, "Save without an address")
        let address = app.textFields["web.address"].firstMatch
        address.tap()
        app.typeText("en.wikipedia.org/wiki/Pendulum")
        XCTAssertTrue(save.isEnabled, "Save stays off with a web address")

        pdf.tap()
        XCTAssertTrue(pdf.isSelected, "Save as PDF could not be chosen")
        XCTAssertFalse(note.isSelected)

        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Save this web page"].firstMatch.waitForNonExistence(timeout: 5), "Cancel did not close it")
    }
}
