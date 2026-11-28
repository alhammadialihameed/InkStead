// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 14 end to end, smart notes: Settings › Audio and AI › AI → an engine on this device → Ask about your notes →
/// a question → an answer, on an iPad (landscape) and an iPhone. The library's turn-on card and the Views panel are in
/// SmartNotesUITests.
///
/// The simulator has no on-device model (a download), and tests have no server or API key: where no engine can be
/// chosen, the test stops at the engine list with XCTSkip.
final class Flow14E2EUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testFlow14AskAboutYourNotes() throws {
        let app = launch()
        openSettingsGroup(app, "settings.group.audio")
        let ai = app.buttons["settings.ai"].firstMatch
        scrollTo(ai, in: app, near: "settings.speech")
        XCTAssertTrue(ai.exists, "no AI in Audio and AI")
        ai.tap()
        turnOnAI(app)
        // The engines are on their own page, behind Language model.
        app.descendants(matching: .any)["ai.settings.engine"].firstMatch.tap()
        let local = app.descendants(matching: .any)["ai.engine.local"].firstMatch
        XCTAssertTrue(local.waitForExistence(timeout: 5), "the AI page lists no engines")
        guard local.isEnabled else {
            throw XCTSkip("no on-device model on the simulator; Ask needs a downloaded model, a server or an API key")
        }
        local.tap()
        app.buttons["settings.done"].firstMatch.tap()

        LibraryTestSteps.showAllNotes(app)
        let ask = app.buttons["library.ask"].firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 10), "no Ask about your notes with AI on")
        ask.tap()
        let field = app.descendants(matching: .any)["ai.ask.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the Ask sheet did not open")
        field.tap()
        app.typeText("What is in the welcome notebook?\n")
        // While it answers there is Stop; the answer is there when Stop has gone.
        let stop = app.buttons["Stop"].firstMatch
        _ = stop.waitForExistence(timeout: 10)
        XCTAssertTrue(stop.waitForNonExistence(timeout: 120), "no answer in two minutes")
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += extra + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        // Settings is in the sidebar in the tablet shell, which can be hidden.
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 10) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "app did not start")
        return app
    }

    /// Opens Settings and the group `id`: beside the list on an iPad, pushed on a phone.
    @MainActor
    private func openSettingsGroup(_ app: XCUIApplication, _ id: String) {
        app.buttons["settings.open"].firstMatch.tap()
        let group = app.buttons[id].firstMatch
        // The groups are a List: rows past the bottom are made only once scrolled to. Swipe the list itself.
        for _ in 0..<6 where !(group.exists && group.isHittable) {
            let anchor = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "settings.group.")).firstMatch
            if anchor.exists { anchor.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
            _ = group.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(group.waitForExistence(timeout: 5), "\(id) is not in Settings")
        group.tap()
    }

    /// AI features is off on a fresh library, and Language model (the way to the engines) shows only once it is on: the switch first, as
    /// SmartNotesUITests.turnOnInSettings (its inner Switch can have a zero frame; then the row, then its switch end).
    @MainActor
    private func turnOnAI(_ app: XCUIApplication) {
        let toggle = app.descendants(matching: .any)["ai.settings.enabled"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "no AI features switch on the AI page")
        if (toggle.value as? String) == "1" { return }
        let inner = toggle.switches.firstMatch
        if inner.exists && inner.isHittable { inner.tap() } else { toggle.tap() }
        // Decided on the switch's own value: Language model can be below the fold, and a second tap would turn AI off.
        if !waitForOn(toggle) {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        XCTAssertTrue(waitForOn(toggle), "AI features did not turn on")
        let engine = app.descendants(matching: .any)["ai.settings.engine"].firstMatch
        scrollTo(engine, in: app, near: "ai.settings.enabled")
        XCTAssertTrue(engine.exists, "no Language model once AI features is on")
    }

    /// Whether `toggle` reads on ("1") within `timeout`.
    @MainActor
    private func waitForOn(_ toggle: XCUIElement, timeout: TimeInterval = 2) -> Bool {
        let on = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1' OR value == 1"), object: toggle)
        return XCTWaiter().wait(for: [on], timeout: timeout) == .completed
    }

    /// Scrolls the detail list until `element` is hittable, swiping on the row `near` (a row of that same list).
    /// Not "any settings. id": on an iPad the first such id is settings.open in the sidebar, outside the list.
    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication, near id: String) {
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            let near = app.descendants(matching: .any)[id].firstMatch
            if near.exists && near.isHittable { near.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
            _ = element.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(element.exists && element.isHittable, "\(element) not reached by scrolling the list")
    }
}
