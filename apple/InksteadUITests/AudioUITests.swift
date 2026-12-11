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
        // The first-recording notice has its own test.
        app.launchArguments += ["-pen.fingerDrawing", "always", "-audio.noticeShown", "YES"]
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
        // Flow 5 `rec-ipad`: Mark moment, Pause and Stop, and what recording does.
        XCTAssertEqual(mark.label, "Mark moment")
        XCTAssertTrue(app.buttons["audio.pause"].firstMatch.exists, "no Pause in the card")
        mark.tap()
        // `rec-marked`: the toast names the mark's number and offers Rename (the card closes first).
        app.buttons["Hide"].firstMatch.tap()
        let marked = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Moment 1 marked at")).firstMatch
        XCTAssertTrue(marked.waitForExistence(timeout: 3), "no numbered toast after Mark moment")
        capsule.tap()
        XCTAssertTrue(app.buttons["audio.stop"].firstMatch.waitForExistence(timeout: 5), "recording card not shown again")
        app.buttons["audio.stop"].firstMatch.tap()

        let show = app.buttons["audio.showPlayer"].firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: 10), "no player after stopping")
        XCTAssertFalse(capsule.exists)
        show.tap()
        XCTAssertTrue(app.otherElements["audio.player"].firstMatch.waitForExistence(timeout: 5) || app.buttons["audio.play"].waitForExistence(timeout: 5))
        let speed = app.buttons["audio.speed"].firstMatch
        // The screen reader's value since M12g: "1 times speed", not the "1×" on screen.
        let normal = speed.value as? String ?? ""
        XCTAssertTrue(normal.hasPrefix("1") && !normal.contains("25"), "speed is not 1×: \(normal)")
        // Flow 5 `player-options`: the speed opens the options, which start with the speed.
        speed.tap()
        // 1.25 or 1,25, depending on the simulator's region; spoken as "1.25 times speed" since M12g.
        let faster = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "25×", "25 times")).firstMatch
        XCTAssertTrue(faster.waitForExistence(timeout: 5), "no speed segments in the playback options")
        faster.tap()
        XCTAssertTrue(faster.isSelected)
        // Follow first (R4), then Build up, Dim future and Off.
        let dim = app.buttons["Dim future"].firstMatch
        XCTAssertTrue(dim.exists, "no Show ink while playing segments")
        dim.tap()
        XCTAssertTrue(dim.isSelected)
        // Flow 5: Skip silence and Keep playing (R11) are in the options.
        XCTAssertTrue(app.descendants(matching: .any)["audio.skipSilence"].firstMatch.exists, "Skip silence is not in the playback options")
        XCTAssertTrue(app.descendants(matching: .any)["audio.keepPlaying"].firstMatch.exists, "Keep playing is not in the playback options")
    }

    /// Flow 5 `rec-first-notice`: the first recording on this device asks to let others know first; Cancel records
    /// nothing. On an iPad, Audio opens the notebook's recordings with Record and Import audio (`recordings`).
    @MainActor
    func testFirstRecordingAsksFirstAndAudioListsTheRecordings() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        app.launchArguments += ["-audio.noticeShown", "NO", "-audio.notice", "YES"]
        UITestLaunch.silenceLogs(app)
        app.launch()

        if !PhoneLibrary.usesTabletShell(app) {
            let library = app.buttons["workspace.library"]
            if library.waitForExistence(timeout: 3) { library.tap() }
            PhoneTabs.tab(app, "Notes").tap()
            let allNotes = app.buttons["notes.allNotes"].firstMatch
            XCTAssertTrue(allNotes.waitForExistence(timeout: 5), "All notes row not found")
            allNotes.tap()
        }
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook")
        notebook.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 10), "canvas not shown")

        if !isPad { app.buttons["editor.more"].firstMatch.tap() }
        app.buttons["editor.record"].firstMatch.tap()
        let start = app.buttons["Start recording"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5), "no notice before the first recording")
        XCTAssertTrue(app.staticTexts["Let others know you are recording"].exists)
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertFalse(app.buttons["audio.capsule"].firstMatch.waitForExistence(timeout: 2), "Cancel started a recording")

        guard isPad else { return }
        let audio = app.buttons["editor.audio"].firstMatch
        XCTAssertTrue(audio.waitForExistence(timeout: 5), "no Audio in the title bar")
        audio.tap()
        XCTAssertTrue(app.staticTexts["Recordings in this notebook"].waitForExistence(timeout: 5), "Audio did not open the recordings")
        XCTAssertTrue(app.buttons["audio.import"].firstMatch.exists, "no Import audio")
        XCTAssertTrue(app.buttons["audio.list.record"].firstMatch.exists, "no Record in the recordings")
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
