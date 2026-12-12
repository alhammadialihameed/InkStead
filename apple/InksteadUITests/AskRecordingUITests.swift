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

    /// Settings › Speech and AI › AI › AI features on, then Done.
    @MainActor
    private func turnOnAI(_ app: XCUIApplication) {
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 10) { LibraryTestSteps.showSidebar(app) }
        settings.tap()
        let group = app.buttons["settings.group.audio"].firstMatch
        for _ in 0..<6 where !(group.exists && group.isHittable) {
            let anchor = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "settings.group.")).firstMatch
            if anchor.exists { anchor.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
            _ = group.waitForExistence(timeout: 1)
        }
        group.tap()
        let ai = app.buttons["settings.ai"].firstMatch
        // Drag the page from its middle: Speech can sit on the bottom edge (more audio rows on an iPad), where a swipe
        // that starts on it does not scroll the page.
        for _ in 0..<6 where !(ai.exists && ai.isHittable) {
            let near = app.descendants(matching: .any)["settings.speech"].firstMatch
            let window = app.windows.firstMatch.frame
            let x = near.exists ? near.frame.midX : window.midX
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: window.midY + window.height * 0.15))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -window.height * 0.35)))
            _ = ai.waitForExistence(timeout: 1)
        }
        ai.tap()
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
