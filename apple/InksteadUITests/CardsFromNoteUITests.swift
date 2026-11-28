// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// LRN-16 (f6-m12): with AI on, Study's Make cards offers "Make cards from a note"; its sheet lists the notes, the
/// deck and how many cards, and Make cards waits for a note. Making the drafts needs a model, which the simulator
/// doesn't have: the core's tests cover the drafts.
final class CardsFromNoteUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testMakeCardsFromANoteAsksForTheNote() {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed"] + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        turnOnAI(app)

        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            let study = SidebarList.row(app, "sidebar.study")
            XCTAssertTrue(study.waitForExistence(timeout: 5), "Study not in the sidebar")
            study.tap()
        } else {
            PhoneTabs.tab(app, "Study").tap()
        }
        let make = app.buttons["study.makeCards"].firstMatch
        XCTAssertTrue(make.waitForExistence(timeout: 10), "no Make cards in Study")
        make.tap()
        let fromNote = app.buttons["study.cardsFromNote"].firstMatch
        XCTAssertTrue(fromNote.waitForExistence(timeout: 5), "no Make cards from a note with AI on")
        fromNote.tap()

        XCTAssertTrue(app.staticTexts["Make cards from a note"].firstMatch.waitForExistence(timeout: 5), "the sheet did not open")
        let makeCards = app.buttons["cards.make"].firstMatch
        XCTAssertTrue(makeCards.exists)
        XCTAssertFalse(makeCards.isEnabled, "Make cards without a note")
        let note = app.buttons["cards.note"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5), "no notes to pick")
        note.tap()
        XCTAssertTrue(note.isSelected, "the note was not picked")
        // The deck sits above the notes (M12e: below 60 notes it was never made, "cards.deck" not found).
        let deck = app.descendants(matching: .any)["cards.deck"].firstMatch
        XCTAssertTrue(deck.waitForExistence(timeout: 5), "no Deck in the sheet")
        if deck.isEnabled {
            XCTAssertTrue(makeCards.isEnabled, "Make cards stays off with a note and a deck")
        }
        app.buttons["cards.close"].firstMatch.tap()
        XCTAssertTrue(makeCards.waitForNonExistence(timeout: 5), "Cancel did not close the sheet")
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
