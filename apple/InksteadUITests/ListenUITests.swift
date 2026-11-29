// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// AUD-26 (f5-m12 "Listen to a note"): More › Listen opens the panel with the note's title, Play, the speeds and Save
/// as recording; Play starts reading with the device's voice and Pause stops it. "As a conversation" needs AI, which
/// is off here.
final class ListenUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testListenReadsTheNotebook() {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        PhoneLibrary.openNotebook(app)

        let more = app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "no More in the title bar")
        more.tap()
        let listen = app.buttons["editor.listen"].firstMatch
        XCTAssertTrue(listen.waitForExistence(timeout: 5), "no Listen in More")
        listen.tap()

        XCTAssertTrue(app.descendants(matching: .any)["listen.panel"].firstMatch.waitForExistence(timeout: 5), "the Listen panel did not open")
        XCTAssertTrue(app.staticTexts["listen.title"].firstMatch.exists, "the panel does not name the note")
        XCTAssertTrue(app.descendants(matching: .any)["listen.speed"].firstMatch.exists, "no speeds")
        XCTAssertTrue(app.buttons["listen.save"].firstMatch.exists, "no Save as recording")
        XCTAssertFalse(app.descendants(matching: .any)["listen.conversation"].firstMatch.exists, "As a conversation with AI off")

        let play = app.buttons["listen.play"].firstMatch
        play.tap()
        // Reading starts (the button, still listen.play, says Pause), or the note has nothing to read or the device
        // no voice for its language: either is said. Both polled: the failure can come late.
        let failure = app.staticTexts["listen.failure"].firstMatch
        let said = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in play.label == "Pause" || failure.exists }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [said], timeout: 15), .completed, "Play did nothing (\(play.label))")
        if play.label == "Pause" { play.tap() }

        app.buttons["listen.close"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["listen.panel"].firstMatch.waitForNonExistence(timeout: 5), "Close did not close it")
    }
}
