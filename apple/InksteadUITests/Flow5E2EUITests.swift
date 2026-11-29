// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 5 end to end, recording and transcript: from launch to the transcript beside the page, on an iPad (landscape)
/// and an iPhone (the open iPhone Duo takes the iPad path). Mark, speed and the options are in AudioUITests.
///
/// The simulator's microphone records silence and the speech model is a download, so the transcript's words are not
/// checked; a build without the speech library stops with XCTSkip where the transcript would open.
final class Flow5E2EUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// A notebook → Record → write while it records → Stop → the player → the transcript beside the page.
    @MainActor
    func testFlow5RecordThenOpenTheTranscript() throws {
        // The system's microphone alert is in the simulator's language: Allow is its last button.
        addUIInterruptionMonitor(withDescription: "Microphone") { alert in
            let buttons = alert.buttons
            guard buttons.count > 0 else { return false }
            buttons.element(boundBy: buttons.count - 1).tap()
            return true
        }
        // The first-recording notice has its own test.
        let app = launch(["-pen.fingerDrawing", "always", "-audio.noticeShown", "YES"])
        let canvas = PhoneLibrary.openNotebook(app)

        // In the bar in a regular width; in More in a compact one (M9): the iPhone, and the open Duo, whose editors take
        // their compact form beside the hinge.
        let record = app.buttons["editor.record"].firstMatch
        if !record.waitForExistence(timeout: 3) { app.buttons["editor.more"].firstMatch.tap() }
        XCTAssertTrue(record.waitForExistence(timeout: 5), "no Record")
        record.tap()
        let capsule = app.buttons["audio.capsule"].firstMatch
        if !capsule.waitForExistence(timeout: 3) {
            // The permission alert is handled on the next interaction.
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(capsule.waitForExistence(timeout: 10), "recording did not start (microphone permission?)")

        EditorPage.point(app, canvas, 0.3, 0.3).press(forDuration: 0.1, thenDragTo: EditorPage.point(app, canvas, 0.6, 0.32))
        // A recording of a moment, not of nothing: the time passes 0:00. The capsule says its time as its value (one
        // button for VoiceOver, so no element of its own inside); the card's time has its own id, audio.elapsed.
        let running = NSPredicate(format: "value MATCHES %@", ".*[1-9].*")
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: running, object: capsule)], timeout: 5),
                       .completed, "the capsule's time did not pass 0:00: \(String(describing: capsule.value))")

        capsule.tap()
        let stop = app.buttons["audio.stop"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 5), "recording card not shown")
        let elapsed = app.staticTexts["audio.elapsed"].firstMatch
        XCTAssertTrue(elapsed.waitForExistence(timeout: 3), "no time on the recording card")
        XCTAssertTrue(elapsed.label.range(of: "[1-9]", options: .regularExpression) != nil,
                      "the card's time did not pass 0:00: \(elapsed.label)")
        stop.tap()
        let show = app.buttons["audio.showPlayer"].firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: 10), "no player after stopping")
        XCTAssertFalse(capsule.exists, "still recording after Stop")
        show.tap()
        XCTAssertTrue(app.buttons["audio.play"].firstMatch.waitForExistence(timeout: 5), "the player did not open")

        // The transcript: in the title bar on an iPad, in More on a phone.
        var transcript = app.buttons["editor.transcript"].firstMatch
        if !transcript.waitForExistence(timeout: 3) {
            app.buttons["editor.more"].firstMatch.tap()
            transcript = app.buttons["editor.more.transcript"].firstMatch
        }
        guard transcript.waitForExistence(timeout: 5) else {
            throw XCTSkip("this build has no speech library, so there is no transcript to open")
        }
        transcript.tap()
        XCTAssertTrue(app.buttons["transcript.close"].firstMatch.waitForExistence(timeout: 5), "the transcript did not open")
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += extra + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")
        return app
    }
}
