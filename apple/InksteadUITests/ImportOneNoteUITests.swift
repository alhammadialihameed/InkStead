// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 1 for OneNote (ORG-19): the import sheet signs in with Microsoft
/// (a made-up account with `-onenote.stub`, as the simulator has no Entra
/// app), lists the notebooks, shows "3. Options" and brings the chosen
/// notebook in. Also "How to export from each app".
final class ImportOneNoteUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testSignInPickANotebookAndImport() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += ["-onenote.stub"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        if PhoneLibrary.usesTabletShell(app) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")

        LibraryTestSteps.openImport(app)
        let howTo = app.buttons["import.howTo"].firstMatch
        XCTAssertTrue(howTo.waitForExistence(timeout: 5), "no export help link")
        howTo.tap()
        XCTAssertTrue(app.staticTexts["Noteful"].firstMatch.waitForExistence(timeout: 5), "the help lists the apps")
        app.buttons["howTo.done"].firstMatch.tap()

        app.buttons["import.app.onenote"].firstMatch.tap()
        let signIn = app.buttons["import.onenote.signIn"].firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 5), "no Sign in with Microsoft")
        XCTAssertTrue(app.switches["import.option.folders"].firstMatch.exists, "no options")
        XCTAssertTrue(app.switches["import.option.recognize"].firstMatch.exists)
        XCTAssertFalse(app.buttons["import.start"].firstMatch.isEnabled, "start before signing in")
        signIn.tap()

        let school = app.buttons["import.onenote.notebook.nb-school"].firstMatch
        XCTAssertTrue(school.waitForExistence(timeout: 10), "notebooks not listed")
        // Only School: Home is unticked.
        app.buttons["import.onenote.notebook.nb-home"].firstMatch.tap()
        let start = app.buttons["import.start"].firstMatch
        XCTAssertTrue(start.isEnabled)
        start.tap()

        let title = app.staticTexts["report.title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20), "no report")
        XCTAssertEqual(title.label, "2 notes are here")
        app.buttons["report.show"].firstMatch.tap()
    }

    @MainActor
    func testOneNoteFileStaysPossible() throws {
        // In landscape, with the sidebar shown, as the test above: on an iPad in portrait the sidebar, and with it the
        // settings button, is hidden (batch 3b: "app did not start" twice; the app had started).
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        if PhoneLibrary.usesTabletShell(app) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")
        LibraryTestSteps.openImport(app)
        let onenote = app.buttons["import.app.onenote"].firstMatch
        XCTAssertTrue(onenote.waitForExistence(timeout: 5))
        onenote.tap()
        // This build has no Microsoft app: the button is there, dimmed.
        let signIn = app.buttons["import.onenote.signIn"].firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 5))
        XCTAssertFalse(signIn.isEnabled)
        XCTAssertTrue(app.staticTexts["import.onenote.notConfigured"].firstMatch.exists)
        app.buttons["import.onenote.useFile"].firstMatch.tap()
        XCTAssertTrue(app.buttons["import.choose"].firstMatch.waitForExistence(timeout: 5), "no file route")
    }
}
