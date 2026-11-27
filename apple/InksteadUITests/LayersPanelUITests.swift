// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The Layers tab of the Pages panel (flow 2, e2-panel-layers, e2-layer-rename, e2-layer-rename-empty):
/// each layer's menu is named "Layer menu"; renaming says what the name is for, and Save is off while
/// the name is empty, with "A layer needs a name.".
final class LayersPanelUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testRenamingALayerNeedsAName() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the Pages panel beside the page is on iPad")
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        let pages = app.buttons["editor.pages"].firstMatch
        XCTAssertTrue(pages.waitForExistence(timeout: 30), "no Pages in the title bar")
        let tab = app.buttons["pages.tab.layers"].firstMatch
        if !tab.exists { pages.tap() }
        XCTAssertTrue(tab.waitForExistence(timeout: 5), "no Layers tab")
        tab.tap()

        let menu = app.buttons["Layer menu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "no Layer menu on the layer")
        menu.tap()
        let rename = app.buttons["Rename"].firstMatch
        XCTAssertTrue(rename.waitForExistence(timeout: 5), "no Rename in the layer menu")
        rename.tap()

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "no Rename layer dialog")
        XCTAssertTrue(alert.staticTexts["The new name is used on every page of this notebook."].exists, "the dialog doesn't say what the name is for")
        // The field first: its Clear button is always in the tree but works (and shows) only while the field has
        // focus with text (InkTextField), so a tap on it before that cleared nothing (batch 2: "no line").
        let field = alert.textFields.firstMatch
        field.tap()
        let clear = alert.buttons["Clear text"].firstMatch
        if clear.waitForExistence(timeout: 1), clear.isHittable {
            clear.tap()
        } else {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 40))
        }
        XCTAssertTrue(alert.staticTexts["A layer needs a name."].waitForExistence(timeout: 3), "no line when the name is empty")
        XCTAssertFalse(alert.buttons["Save"].isEnabled, "Save is on with an empty name")
        alert.buttons["Cancel"].tap()
    }
}
