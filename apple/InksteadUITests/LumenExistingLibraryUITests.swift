// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Only the first launch prepares a synthetic library. The following launches
/// must use the profile the user just left, including its workspace and welcome.
@MainActor
final class LumenExistingLibraryUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func element(_ id: String) -> XCUIElement {
        let item = app.descendants(matching: .any)[id].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 15), id)
        return item
    }

    private func prepareLibrary() {
        UITestLaunch.silenceLogs(app)
        app.launchArguments = UITestLaunch.fresh(firstRunDone: false) + [
            "-ui.onboarding.completed", "NO", "-pen.writingHand", ""
        ]
        app.launch()
        for id in ["onboarding.start", "onboarding.next", "onboarding.skip", "onboarding.notNow", "onboarding.continue"] {
            element(id).tap()
        }
        XCTAssertTrue(app.buttons["onboarding.start"].firstMatch.waitForNonExistence(timeout: 10))
        _ = element(PhoneLibrary.usesTabletShell(app) ? "library.new" : "notes.allNotes")
    }

    private func resume(_ extra: [String] = []) {
        app.terminate()
        app.launchArguments = extra
        app.launch()
        XCTAssertFalse(app.buttons["onboarding.start"].firstMatch.waitForExistence(timeout: 2))
    }

    func testRelaunchKeepsTheWelcomeAndTheFrontNotebook() {
        prepareLibrary()
        PhoneLibrary.openNotebook(app)
        let title = element("editor.title").label
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        defer { XCUIDevice.shared.orientation = .portrait }
        resume(pad ? ["-ui.windowWidth", "700"] : [])
        _ = element("editor.canvas")
        if pad {
            XCUIDevice.shared.orientation = .landscapeLeft
            _ = element("editor.canvas")
        }
        XCTAssertEqual(element("editor.title").label, title)
        element("editor.more").tap()
        XCTAssertTrue(element("editor.newTab").isHittable)
        element("editor.library").tap()
        element("workspace.pill").tap()
        XCTAssertEqual(element("editor.title").label, title)
    }

    func testReturningToAllNotesKeepsNewClearOfOpenTabs() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "The compact library has a floating New button")
        let reader = try LumenPDF.open()
        reader.buttons["pdf.back"].firstMatch.tap()
        let pill = reader.buttons["workspace.pill"].firstMatch
        let new = reader.buttons["library.new"].firstMatch
        XCTAssertTrue(pill.waitForExistence(timeout: 10))
        XCTAssertTrue(new.waitForExistence(timeout: 5))
        XCTAssertFalse(pill.frame.intersects(new.frame))
        new.tap()
        XCTAssertTrue(reader.buttons["new.notebook"].firstMatch.waitForExistence(timeout: 5))
    }

    func testCrashPromptKeepsTheOpenDraftAvailable() throws {
        prepareLibrary()
        LibraryTestSteps.showAllNotes(app)
        LibraryTestSteps.newItem(app, "new.note").tap()
        let marker = "Optics lab draft"
        let text = element("markdown.text")
        text.tap()
        app.typeText(marker)
        XCTAssertTrue((text.value as? String)?.contains(marker) == true)
        // Leave with a dirty editor. Backgrounding runs the app's normal save
        // before the launch crash. Killing the process here bypasses that save.
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        app.terminate()

        // Crash the next launch using the existing signal-handler test switch.
        // Never send a report. A single crash should preserve the normal workspace.
        // The asynchronous crash report can otherwise stop the test at the
        // next interaction before the draft assertion runs.
        continueAfterFailure = true
        let expected = XCTExpectedFailure.Options()
        expected.isStrict = false
        expected.issueMatcher = { $0.compactDescription.hasSuffix("org.inkstead.app crashed") }
        XCTExpectFailure("Intentional launch crash before recovering the draft", options: expected)
        app.launchArguments = ["-privacy.crashReports", "ask", "-crash.injectAtLaunch"]
        app.launch()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 30))
        app.launchArguments = ["-privacy.crashReports", "ask"]
        app.launch()
        let later = element("crash.notNow")
        XCTAssertFalse(app.buttons["onboarding.start"].exists)
        later.tap()
        let pill = app.buttons["workspace.pill"].firstMatch
        if pill.waitForExistence(timeout: 3) { pill.tap() }
        let recovered = element("markdown.text")
        XCTAssertTrue((recovered.value as? String)?.contains(marker) == true)
    }

    func testPhoneLaunchAndSubsequentTabRestoration() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "Only the phone shell has a Voice tab")
        prepareLibrary()
        resume()
        _ = element("notes.allNotes")
        let bar = app.tabBars.firstMatch
        let notes = bar.buttons["Notes"].firstMatch
        XCTAssertTrue(notes.waitForExistence(timeout: 5))
        XCTAssertTrue(notes.isSelected)
        XCTAssertEqual(bar.buttons.allElementsBoundByIndex.map(\.label), ["Today", "Notes", "Study", "Tasks", "Voice"])
        element("lumen.notes.search").tap()
        _ = element("search.field")
        XCTAssertTrue(notes.isSelected)
        PhoneLibrary.back(app)
        _ = element("notes.allNotes")
        let voice = bar.buttons["Voice"].firstMatch
        voice.tap()
        element("voice.conversation").tap()
        _ = element("voice.mic")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        resume()
        let inbox = element("voice.conversation")
        XCTAssertTrue(voice.isSelected)
        inbox.tap()
        _ = element("voice.mic")
        app.open(try XCTUnwrap(URL(string: "inkstead://tasks")))
        _ = element("tasks.list.all")
        XCTAssertTrue(bar.buttons["Tasks"].firstMatch.isSelected)
        // Each tab keeps its own Settings button in the tree; the first one can be the Voice tab's, out of sight.
        _ = element("settings.open")
        let settings = app.buttons.matching(identifier: "settings.open").allElementsBoundByIndex.first { $0.isHittable }
        try XCTUnwrap(settings, "no Settings button in sight on Tasks").tap()
        element("settings.done").tap()
        _ = element("tasks.list.all")
        notes.tap()
        _ = element("notes.allNotes")
    }

    func testNarrowTabletRetainsTheFrontTabThroughRotation() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "The sidebar belongs to the tablet shell")
        defer { XCUIDevice.shared.orientation = .portrait }
        prepareLibrary()
        PhoneLibrary.openNotebook(app)
        // A single notebook has no tab strip. Library in More keeps the tab open.
        element("editor.more").tap()
        element("editor.library").tap()
        _ = element("workspace.pill")
        LibraryTestSteps.newItem(app, "new.note").tap()
        _ = element("markdown.title")
        XCTAssertEqual(app.buttons.matching(identifier: "workspace.tab").count, 2)
        XCUIDevice.shared.orientation = .landscapeLeft
        resume(["-ui.windowWidth", "700"])
        _ = element("markdown.title")
        XCTAssertEqual(app.windows.firstMatch.frame.width, 700, accuracy: 1)
        XCTAssertEqual(app.buttons.matching(identifier: "workspace.tab").count, 2)
        XCUIDevice.shared.orientation = .portrait
        _ = element("markdown.title")
        XCTAssertEqual(app.buttons.matching(identifier: "workspace.tab").count, 2)
        element("workspace.library").tap()
        LibraryTestSteps.showSidebar(app)
        XCTAssertTrue(element("sidebar.allNotes").isSelected)
    }
}
