// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// AUD-25 (f5-m12 "Recording: Ask", "Ask during the recording"): with AI on, the recording card has Ask; it opens the
/// panel, and a question without a live transcript offers to turn it on (the simulator has no speech model, so no
/// answer is checked here; the core's tests cover the answers and their moments).
final class AskRecordingUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testAskDuringTheRecording() {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-audio.noticeShown", "YES", "-speech.live", "NO"]
        addUIInterruptionMonitor(withDescription: "Microphone") { alert in
            let buttons = alert.buttons
            guard buttons.count > 0 else { return false }
            buttons.element(boundBy: buttons.count - 1).tap()
            return true
        }
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        turnOnAI(app)

        PhoneLibrary.openNotebook(app)
        if !PhoneLibrary.usesTabletShell(app) { app.buttons["editor.more"].firstMatch.tap() }
        app.buttons["editor.record"].firstMatch.tap()
        let capsule = app.buttons["audio.capsule"].firstMatch
        if !capsule.waitForExistence(timeout: 3) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(capsule.waitForExistence(timeout: 10), "recording did not start")
        capsule.tap()

        let ask = app.buttons["audio.ask"].firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 5), "no Ask in the recording card with AI on")
        ask.tap()
        XCTAssertTrue(app.descendants(matching: .any)["askRec.panel"].firstMatch.waitForExistence(timeout: 5), "the Ask panel did not open")
        let field = app.descendants(matching: .any)["askRec.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no question field")
        field.tap()
        app.typeText("What did she say about the deadline?\n")
        // The live transcript is off: the panel offers to turn it on (or, with one running, an answer comes).
        let turnOn = app.buttons["askRec.turnOnLive"].firstMatch
        let entry = app.descendants(matching: .any)["askRec.entry"].firstMatch
        XCTAssertTrue(turnOn.waitForExistence(timeout: 20) || entry.exists, "the question got no answer and no way on")

        app.buttons["askRec.close"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["askRec.panel"].firstMatch.waitForNonExistence(timeout: 5))
        // Stop the recording again.
        capsule.tap()
        let stop = app.buttons["audio.stop"].firstMatch
        if stop.waitForExistence(timeout: 5) { stop.tap() }
    }

    /// Settings › AI › AI features on, then Done.
    @MainActor
    private func turnOnAI(_ app: XCUIApplication) {
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 10) { LibraryTestSteps.showSidebar(app) }
        settings.tap()
        LibraryTestSteps.openAISettings(app)
        let toggle = app.descendants(matching: .any)["ai.settings.enabled"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "no AI features switch")
        let on = NSPredicate(format: "value == '1' OR value == 1")
        if !on.evaluate(with: toggle) {
            let inner = toggle.switches.firstMatch
            if inner.exists && inner.isHittable { inner.tap() } else { toggle.tap() }
            if XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: on, object: toggle)], timeout: 2) != .completed {
                toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            }
        }
        app.buttons["settings.done"].firstMatch.tap()
    }
}
