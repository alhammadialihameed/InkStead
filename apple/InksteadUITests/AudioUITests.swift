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
        app.launchArguments += ["-pen.fingerDrawing", "always", "-ui.language", "en", "-AppleLanguages", "(en)"]
        addUIInterruptionMonitor(withDescription: "Microphone") { alert in
            for label in ["Allow", "OK"] where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
        // UI-15: past the first run, in a new library with only the sample.
        app.launchArguments += ["-ui.onboarding.completed", "YES", "-library.reset"]
        app.launch()

        if !isPad {
            // Tabs from an earlier run come back over the library (M9).
            let library = app.buttons["workspace.library"]
            if library.waitForExistence(timeout: 3) { library.tap() }
            app.tabBars.buttons["Notes"].tap()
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

        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3))
        start.press(forDuration: 0.1, thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.32)))
        sleep(2)

        capsule.tap()
        let mark = app.buttons["audio.mark"].firstMatch
        XCTAssertTrue(mark.waitForExistence(timeout: 5), "recording card not shown")
        mark.tap()
        XCTAssertTrue(app.staticTexts["Marked moment"].waitForExistence(timeout: 3), "the mark is not in the timeline")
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
    }
}
