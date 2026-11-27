// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Records in a notebook while drawing, marks a moment, stops, and opens the
/// player and its options (AUD-01 to AUD-05). The simulator's microphone
/// gives silence, which is enough for the file and the controls.
final class AudioUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated {
            XCUIDevice.shared.orientation = .portrait
        }
        super.tearDown()
    }

    @MainActor
    func testRecordMarkStopAndPlay() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
        }
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always"]
        // The system's alert is in the simulator's own language: Allow is its last button.
        addUIInterruptionMonitor(withDescription: "Microphone") { alert in
            let buttons = alert.buttons
            guard buttons.count > 0 else { return false }
            buttons.element(boundBy: buttons.count - 1).tap()
            return true
        }
        // UI-15: past the first run, in a new library with only the sample.
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()

        if !PhoneLibrary.usesTabletShell(app) {
            // Tabs from an earlier run come back over the library (M9).
            let library = app.buttons["workspace.library"]
            if library.waitForExistence(timeout: 3) { library.tap() }
            PhoneTabs.tab(app, "Notes").tap()
            let allNotes = app.buttons["notes.allNotes"].firstMatch
            XCTAssertTrue(allNotes.waitForExistence(timeout: 5), "All notes row not found")
            allNotes.tap()
        }
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "canvas not shown")

        // On iPhone the microphone is in the More menu (M9).
        if !isPad { app.buttons["editor.more"].firstMatch.tap() }
        app.buttons["editor.record"].firstMatch.tap()
        let capsule = app.buttons["audio.capsule"].firstMatch
        if !capsule.waitForExistence(timeout: 3) {
            // The permission prompt shows up as an interruption on the next interaction.
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(capsule.waitForExistence(timeout: 10), "recording did not start")

        let start = EditorPage.point(canvas, 0.3, 0.3)
        start.press(forDuration: 0.1, thenDragTo: EditorPage.point(canvas, 0.6, 0.32))
        sleep(2)

        capsule.tap()
        let mark = app.buttons["audio.mark"].firstMatch
        XCTAssertTrue(mark.waitForExistence(timeout: 5), "recording card not shown")
        mark.tap()
        XCTAssertTrue(app.staticTexts["Marked moment 1"].waitForExistence(timeout: 3), "the mark is not numbered in the timeline")
        app.buttons["audio.stop"].firstMatch.tap()

        let show = app.buttons["audio.showPlayer"].firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: 10), "no player after stopping")
        XCTAssertFalse(capsule.exists)
        show.tap()
        XCTAssertTrue(app.otherElements["audio.player"].firstMatch.waitForExistence(timeout: 5) || app.buttons["audio.play"].waitForExistence(timeout: 5))
        let speed = app.buttons["audio.speed"].firstMatch
        XCTAssertEqual(speed.value as? String, "1×")
        speed.tap()
        // 1.25× or 1,25×, depending on the simulator's region.
        let faster = speed.value as? String ?? ""
        XCTAssertTrue(faster.hasPrefix("1") && faster.contains("25") && faster.hasSuffix("×"), faster)

        app.buttons["audio.options"].firstMatch.tap()
        let dim = app.buttons["audio.mode.dimFuture"].firstMatch
        XCTAssertTrue(dim.waitForExistence(timeout: 5), "playback options not shown")
        dim.tap()
        XCTAssertTrue(dim.isSelected)
        // Flow 5: Skip silence is in the options.
        XCTAssertTrue(app.descendants(matching: .any)["audio.skipSilence"].firstMatch.exists, "Skip silence is not in the playback options")
    }

    /// Flow 5: search inside the notebook opens as a bar under the title bar
    /// with the field, the count and Done.
    @MainActor
    func testFindInNotebookBarOpensCountsAndCloses() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("The find button is in the iPad title bar; phones reach it through More.")
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()

        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in the library")
        notebook.tap()
        // Find in notebook is in More (Ali, 2026-11-26).
        let more = app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "no More in the title bar")
        more.tap()
        let find = app.buttons["editor.find"].firstMatch
        XCTAssertTrue(find.waitForExistence(timeout: 5), "no Find in notebook in More")
        find.tap()
        // An InkSearchField since #727: a multi-line SwiftUI field with the search trait, so it is a text view or a
        // search field to XCUITest, not a text field.
        let field = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND (elementType == %d OR elementType == %d OR elementType == %d)", "find.field",
            XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue,
            XCUIElement.ElementType.searchField.rawValue
        )).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the find bar did not open")
        field.tap()
        field.typeText("zzzz")
        // The sample's pages are read first, then the count shows.
        let position = app.staticTexts["find.position"].firstMatch
        XCTAssertTrue(position.waitForExistence(timeout: 60), "no match count")
        XCTAssertEqual(position.label, "No matches")
        // e2-find-none: the line says what was looked for; both arrows are off and 44 pt.
        let none = app.staticTexts["find.none"].firstMatch
        XCTAssertTrue(none.exists, "no line under the bar when nothing matches")
        XCTAssertTrue(none.label.contains("“zzzz”"), "the line doesn't quote the search: \(none.label)")
        for id in ["find.previous", "find.next"] {
            let arrow = app.buttons[id].firstMatch
            XCTAssertFalse(arrow.isEnabled, "\(id) is on with nothing found")
            XCTAssertGreaterThanOrEqual(min(arrow.frame.width, arrow.frame.height), 44 - 0.01, "\(id) is \(arrow.frame.size)")
        }
        app.buttons["find.done"].firstMatch.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "Done did not close the bar")
    }
}
