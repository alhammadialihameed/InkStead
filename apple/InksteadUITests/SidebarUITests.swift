// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The iPad sidebar is the system's sidebar list (HIG: Sidebars; HIG audit #5): its places are rows of one list,
/// with Search as a row, and choosing one shows it beside the sidebar.
final class SidebarUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
        // In landscape, where the system shows the sidebar beside the content; in portrait it is hidden behind Show
        // Sidebar (batch 4: no sidebar.allNotes on a portrait iPad).
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    func testTheSidebarIsTheSystemsListWithSearchAsARow() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad sidebar")
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let allNotes = app.buttons["sidebar.allNotes"].firstMatch
        // Should a split view still start with it hidden, Show Sidebar brings it.
        if !allNotes.waitForExistence(timeout: 10), app.buttons["ToggleSidebar"].firstMatch.exists {
            app.buttons["ToggleSidebar"].firstMatch.tap()
        }
        XCTAssertTrue(allNotes.waitForExistence(timeout: 10), "no All notes in the sidebar")
        // One system list holds the places (a collection view since iOS 16).
        let list = app.collectionViews.containing(.button, identifier: "sidebar.allNotes").firstMatch
        XCTAssertTrue(list.exists, "the sidebar is not a list")
        XCTAssertTrue(list.buttons["sidebar.search"].exists, "Search is not a row of the sidebar")
        XCTAssertTrue(list.buttons["sidebar.trash"].exists, "Trash is not in the sidebar list")
        // Search opens the search page with its field.
        list.buttons["sidebar.search"].tap()
        XCTAssertTrue(app.searchFields["search.field"].firstMatch.waitForExistence(timeout: 5), "Search did not open")
    }
}
