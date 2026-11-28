// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// DS-1, the selected look (Ali, 2026-11-28: "many buttons and switches are hard to read in dark/light mode"): a
/// selected button is the accent-container fill and a 1.5 pt accent edge, not the fill alone. Screenshots of the
/// editor's bar with Draw with finger on, in the light and the dark theme, for the hand check, and the button says it
/// is selected.
final class SelectedLookUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testASelectedBarButtonInLight() throws {
        try selectedBar(theme: "light")
    }

    @MainActor
    func testASelectedBarButtonInDark() throws {
        try selectedBar(theme: "dark")
    }

    @MainActor
    private func selectedBar(theme: String) throws {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh() + ["-ui.theme", theme]
        UITestLaunch.silenceLogs(app)
        app.launch()
        PhoneLibrary.openNotebook(app)

        // On a phone Draw with finger is in the tray's More tools; the tool tray's pen is selected there instead.
        let finger = app.buttons["editor.fingerDrawing"].firstMatch
        let selected: XCUIElement
        if finger.waitForExistence(timeout: 5), finger.isHittable {
            if !finger.isSelected { finger.tap() }
            selected = finger
        } else {
            selected = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tool.' AND selected == true")).firstMatch
        }
        XCTAssertTrue(selected.waitForExistence(timeout: 5), "no selected button in the bar or the tray")
        XCTAssertTrue(selected.isSelected, "\(selected.identifier) doesn't say it is selected")

        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "selected-look-\(theme)"
        shot.lifetime = .keepAlways
        add(shot)
        let bar = app.otherElements["editor.titleBar"].firstMatch
        if bar.exists {
            let close = XCTAttachment(screenshot: bar.screenshot())
            close.name = "selected-look-\(theme)-bar"
            close.lifetime = .keepAlways
            add(close)
        }
    }
}
