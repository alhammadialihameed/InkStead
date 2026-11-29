// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// AUD-23 in a Markdown note (provisional, not on a board: as the notebook has it): with AI on, Views in the title bar
/// opens the note's views beside the text on an iPad and as a sheet on an iPhone.
final class MarkdownViewsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testViewsOpenFromAMarkdownNote() {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed"] + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        turnOnAI(app)

        LibraryTestSteps.showAllNotes(app)
        let note = app.buttons["library.note"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 10), "no Markdown note in All notes")
        note.tap()
        let views = app.buttons["markdown.views"].firstMatch
        XCTAssertTrue(views.waitForExistence(timeout: 10), "no Views in the Markdown title bar with AI on")
        views.tap()
        let panel = app.descendants(matching: .any)["views.panel"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 5), "the views did not open")
        XCTAssertTrue(app.buttons["views.add"].firstMatch.exists, "no Add view")
        app.buttons["views.close"].firstMatch.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5), "Close did not close the views")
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
        for _ in 0..<6 where !(ai.exists && ai.isHittable) {
            let near = app.descendants(matching: .any)["settings.speech"].firstMatch
            if near.exists && near.isHittable { near.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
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
