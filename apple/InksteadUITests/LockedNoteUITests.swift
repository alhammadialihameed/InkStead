// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The quick note on the real lock screen (UI-26) is limited to that note. Nothing is faked: the app stays locked.
final class LockedNoteUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testTheQuickNoteShowsNothingOfOtherNotes() throws {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        let fresh = UITestLaunch.fresh()
        app.launchArguments = fresh
        UITestLaunch.silenceLogs(app)
        app.launch()

        // The control, unlocked.
        LibraryTestSteps.showAllNotes(app)
        newNote(app, typing: "\nSecret CANARY-TEXT")
        closeNote(app)
        newNote(app, typing: "\nOpen me [[")
        let offered = app.buttons.matching(identifier: "linkPicker.note")
        XCTAssertTrue(offered.firstMatch.waitForExistence(timeout: 10), "the control: the list did not show")
        let names = offered.allElementsBoundByIndex.map(\.label).filter { !$0.isEmpty }
        XCTAssertFalse(names.isEmpty, "the control: the list has no names")
        app.typeText("x]]")
        closeNote(app)
        app.terminate()

        // The same library, locked as Settings would leave it.
        app.launchArguments = fresh.filter { $0 != "-library.reset" }
            + ["-privacy.appLock", #""{\"after\":0,\"on\":true,\"quickCapture\":true}""#]
        app.launch()
        let quickNote = app.buttons["applock.quickNote"].firstMatch
        tapQuickNote(quickNote)
        let text = try XCTUnwrap(editorInFront(app), "the quick note did not open")
        text.tap()
        app.typeText("\nMine [[")
        XCTAssertTrue(waitForValue(of: text, containing: "Mine [["), "typing did not reach the quick note")
        XCTAssertFalse(offered.firstMatch.waitForExistence(timeout: 3), "more than the quick note shows over the lock")
        for name in names + ["CANARY-TEXT"] {
            let shown = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", name))
            XCTAssertFalse(shown.allElementsBoundByIndex.contains { $0.isHittable }, "another note shows over the lock")
            XCTAssertFalse((text.value as? String ?? "").contains(name), "another note's text is in the quick note")
        }
        for id in ["markdown.info", "markdown.more", "markdown.back", "markdown.formatting", "markdown.simpleBar"] {
            let shown = app.descendants(matching: .any).matching(identifier: id)
            XCTAssertFalse(shown.allElementsBoundByIndex.contains { $0.isHittable }, "\(id) shows over the lock")
        }

        // Done goes back to the lock, and the next quick note doesn't show this one.
        app.typeText(" mine. ")
        XCTAssertTrue(waitForValue(of: text, containing: "mine. "), "typing did not reach the quick note")
        let typed = try XCTUnwrap(text.value as? String)
        app.buttons["lockedNote.done"].firstMatch.tap()
        XCTAssertTrue(quickNote.waitForExistence(timeout: 10), "Done did not go back to the lock screen")
        XCTAssertTrue(app.buttons["applock.unlock"].firstMatch.exists)
        tapQuickNote(quickNote)
        let second = try XCTUnwrap(editorInFront(app), "the second quick note did not open")
        let blank = try XCTUnwrap(second.value as? String)
        XCTAssertFalse(blank.contains("Mine"), "the second quick note shows the first")
        XCTAssertEqual(blank.split(whereSeparator: \.isNewline).count, 1, "the second quick note has more than its title")
        app.buttons["lockedNote.done"].firstMatch.tap()
        XCTAssertTrue(quickNote.waitForExistence(timeout: 10), "Done did not go back to the lock screen")

        // The inbox keeps both captures, including the blank one. Open them to read their full text.
        app.terminate()
        app.launchArguments = fresh.filter { $0 != "-library.reset" }
        app.launch()
        LibraryTestSteps.openFolder(app, startingWith: "Inbox")
        let saved = app.buttons.matching(identifier: "library.note")
        XCTAssertTrue(saved.firstMatch.waitForExistence(timeout: 15), "the quick note was not saved")
        let notes = saved.allElementsBoundByIndex
        XCTAssertEqual(notes.count, 2, "expected one typed quick note and one blank quick note")
        var savedTexts: [String] = []
        for note in notes {
            note.tap()
            let opened = try XCTUnwrap(editorInFront(app), "the saved note did not open")
            savedTexts.append(try XCTUnwrap(opened.value as? String))
            closeNote(app)
        }
        XCTAssertEqual(savedTexts.sorted(), [typed, blank].sorted(), "the quick notes did not keep their exact text")
    }

    @MainActor
    private func tapQuickNote(_ button: XCUIElement) {
        XCTAssertTrue(button.waitForExistence(timeout: 15), "no Quick note on the lock screen")
        // The lock screen asks the system to authenticate when it appears. The button is already
        // in Inkstead's accessibility tree while the system prompt can still take the tap.
        let authentication = XCUIApplication(bundleIdentifier: "com.apple.LocalAuthenticationUIService")
        let cancel = authentication.buttons["Cancel"].firstMatch
        if cancel.waitForExistence(timeout: 5) { cancel.tap() }
        XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 10), "Quick note cannot be tapped")
        button.tap()
    }

    /// The editor in front, by either id, so that the checks decide and not the editor's name. A note the app reopened
    /// behind the lock is in the tree too, but nothing can tap it.
    @MainActor
    private func editorInFront(_ app: XCUIApplication) -> XCUIElement? {
        let editors = app.textViews.matching(NSPredicate(format: "identifier IN %@", ["lockedNote.text", "markdown.text"]))
        let end = Date().addingTimeInterval(10)
        repeat {
            if let front = editors.allElementsBoundByIndex.first(where: \.isHittable) { return front }
            _ = editors.firstMatch.waitForExistence(timeout: 1)
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        } while Date() < end
        return nil
    }

    @MainActor
    private func newNote(_ app: XCUIApplication, typing typed: String) {
        LibraryTestSteps.newItem(app, "new.note").tap()
        let text = app.textViews["markdown.text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 10), "the note did not open")
        text.tap()
        app.typeText(typed)
    }

    @MainActor
    private func closeNote(_ app: XCUIApplication) {
        app.buttons["markdown.back"].firstMatch.tap()
        XCTAssertTrue(app.buttons["library.new"].firstMatch.waitForExistence(timeout: 10), "the note did not close")
    }

    @MainActor
    private func waitForValue(of element: XCUIElement, containing part: String) -> Bool {
        let typed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", part), object: element)
        return XCTWaiter().wait(for: [typed], timeout: 5) == .completed
    }
}
