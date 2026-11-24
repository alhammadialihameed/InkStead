// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The More tools panel in a UI test. Its sections are lazy grids, so a tile below the fold
/// exists only once the panel is scrolled to it (#493, #495).
enum MoreToolsPanel {
    /// The tile `id`, with the panel scrolled until it is there and can be tapped.
    @MainActor
    static func tile(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        let tile = app.buttons[id].firstMatch
        // Any type: as a container it may show as a scroll view or as a plain group.
        let panel = app.descendants(matching: .any)["moreTools.panel"].firstMatch
        guard panel.waitForExistence(timeout: 5) else { return tile }
        var swipes = 0
        while !(tile.exists && tile.isHittable), swipes < 6 {
            panel.swipeUp(velocity: .slow)
            swipes += 1
        }
        return tile
    }
}
