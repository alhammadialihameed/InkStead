// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 14 (AUD-22, S1): the library's "Turn on AI features" card, its Turn on (Settings › AI with the switch
/// first) and Not now, and in a notebook the More row "Turn on AI features" and, once AI is on, the Views
/// button with its panel. On an iPad and on an iPhone (All notes).
final class SmartNotesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(card: Bool, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = extra + UITestLaunch.fresh()
        if card, let at = arguments.firstIndex(of: "-library.aiCard"), at + 1 < arguments.count { arguments[at + 1] = "YES" }
        app.launchArguments += arguments
        UITestLaunch.silenceLogs(app)
        app.launch()
        // The open Duo is phone idiom with the tablet shell: no Notes tab there, the library home is the card's place.
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneLibrary.showNotes(app)
            app.buttons["notes.allNotes"].firstMatch.tap()
        }
        return app
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor
    private func turnOnInSettings(_ app: XCUIApplication) {
        let toggle = element(app, "ai.settings.enabled")
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "no AI features switch first in Settings › AI")
        XCTAssertFalse(element(app, "ai.settings.feature.askSelection").exists, "feature switches show while AI is off")
        XCTAssertFalse(element(app, "ai.settings.engine").exists, "the engine shows while AI is off")
        // The inner Switch can be in the tree with a zero frame: tap it only when it can be hit, else the toggle row.
        let inner = toggle.switches.firstMatch
        if inner.exists && inner.isHittable {
            inner.tap()
        } else {
            toggle.tap()
        }
        // A tap on the row's label does not flip every Toggle: then the switch end of the row (trailing in English).
        // Decided on the switch's own value, not on a row below it: a second tap would turn AI off again.
        let on = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1' OR value == 1"), object: toggle)
        if XCTWaiter().wait(for: [on], timeout: 2) != .completed {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        XCTAssertTrue(element(app, "ai.settings.feature.askSelection").waitForExistence(timeout: 5), "no feature switches once AI is on")
        XCTAssertTrue(element(app, "ai.settings.feature.noteViews").exists, "no Note views switch")
        app.buttons["Done"].firstMatch.tap()
    }

    @MainActor
    func testHomeAppearsAfterEnablingAndOpensPrivacy() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        let app = launch(card: true, ["-lumen.ai"])
        let home = element(app, "library.aiHome")
        XCTAssertTrue(element(app, "library.aiCard").waitForExistence(timeout: 15))
        XCTAssertFalse(home.exists)
        app.buttons["Turn on"].firstMatch.tap()
        turnOnInSettings(app)
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        home.tap()
        XCTAssertTrue(element(app, "ai.home.engine").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "ai.home.views").waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "ai.home.recording").exists)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir)
                .appendingPathComponent("ipad-ai-home.png"))
        }
        element(app, "ai.home.privacy").tap()
        XCTAssertTrue(element(app, "ai.settings.excludeTags").waitForExistence(timeout: 5))
    }

    @MainActor
    func testLibraryCardTurnOnOpensTheSwitch() {
        let app = launch(card: true)
        let card = element(app, "library.aiCard")
        XCTAssertTrue(card.waitForExistence(timeout: 15), "no Turn on AI features card on the library home")
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "this iPad." : "this iPhone."
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label ENDSWITH %@", device)).firstMatch.exists,
                      "the card does not name \(device)")
        let turnOn = app.buttons["Turn on"].firstMatch
        XCTAssertGreaterThanOrEqual(turnOn.frame.height, 44 - 0.01, "Turn on is \(turnOn.frame.height) pt high")
        turnOn.tap()
        turnOnInSettings(app)
        XCTAssertTrue(card.waitForNonExistence(timeout: 5), "the card stayed after AI was turned on")
    }

    /// At the largest text size the card is the short form with a capped height, so All notes shows under it (it was
    /// 897 pt tall on an iPhone and hid the library).
    @MainActor
    func testAtTheLargestTextSizeTheCardIsShortAndAllNotesShows() {
        let app = launch(card: true, ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let card = element(app, "library.aiCard")
        XCTAssertTrue(card.waitForExistence(timeout: 15), "no Turn on AI features card on the library home")
        XCTAssertLessThanOrEqual(card.frame.height, 241, "the card is \(card.frame.height) pt tall at the largest text size")
        XCTAssertTrue(card.buttons["Turn on"].firstMatch.exists, "no Turn on in the short card")
        XCTAssertTrue(card.buttons["Not now"].firstMatch.exists, "no close button in the short card")
        // All notes shows: its first tile starts on screen, under the card.
        let tile = app.buttons.matching(NSPredicate(format: "identifier IN %@", ["library.notebook", "library.note", "library.file"])).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 10), "no tile in All notes")
        XCTAssertLessThan(tile.frame.minY, app.windows.firstMatch.frame.maxY, "All notes starts below the screen")
        XCTAssertGreaterThanOrEqual(tile.frame.minY, card.frame.maxY - 0.5, "a tile is under the card")
    }

    @MainActor
    func testNotNowHidesTheCardForGood() {
        let app = launch(card: true)
        let card = element(app, "library.aiCard")
        XCTAssertTrue(card.waitForExistence(timeout: 15), "no Turn on AI features card")
        app.buttons["Not now"].firstMatch.tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 5), "Not now did not hide the card")
    }

    @MainActor
    func testNotebookMoreTurnsAIOnAndViewsAppear() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the notebook's More is checked on iPad; the phone sheet in PhoneUITests")
        let app = launch(card: false)
        EditorPage.openNewNotebook(app)
        XCTAssertFalse(element(app, "editor.views").exists, "Views shows while AI is off")
        let more = app.buttons["editor.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "no More in the editor")
        more.tap()
        let row = element(app, "editor.turnOnAI")
        XCTAssertTrue(row.waitForExistence(timeout: 5), "no Turn on AI features in More while AI is off")
        row.tap()
        turnOnInSettings(app)

        let views = element(app, "editor.views")
        XCTAssertTrue(views.waitForExistence(timeout: 5), "no Views button once AI is on")
        views.tap()
        XCTAssertTrue(element(app, "views.panel").waitForExistence(timeout: 5), "Views did not open the panel")
        XCTAssertTrue(element(app, "views.empty").waitForExistence(timeout: 5), "a new notebook's panel does not say it has no views")
        XCTAssertTrue(element(app, "views.add").exists, "no Add view")
        more.tap()
        XCTAssertFalse(element(app, "editor.turnOnAI").waitForExistence(timeout: 2), "Turn on AI features stayed in More with AI on")
    }
}
