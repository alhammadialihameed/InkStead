// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The editor's page as a test touches it. The `editor.canvas` element is the whole page: an A4 page at the width of an
/// iPad in landscape is taller than the window (1396 pt in 688), so its normalized offsets past the middle land on
/// the tool tray or below the screen. These points are fractions of the part of the page on screen, above the tray:
/// for "somewhere on the page" (a stroke, a scroll). A spot of the page's own content (empty paper under the welcome
/// text, a tape strip, a table cell) keeps `canvas.coordinate(withNormalizedOffset:)`, which is a fraction of the page.
enum EditorPage {
    @MainActor
    static func point(_ app: XCUIApplication, _ canvas: XCUIElement, _ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        let page = canvas.frame
        let window = app.windows.firstMatch.frame
        let tray = app.descendants(matching: .any)["toolTray"].firstMatch
        let trayTop = tray.exists && tray.frame.height > 0 ? tray.frame.minY : window.maxY
        let top = max(page.minY, window.minY)
        let bottom = min(page.maxY, trayTop, window.maxY)
        return canvas.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: x * page.width, dy: top - page.minY + y * max(bottom - top, 1)))
    }

    /// The same point for a helper that has only the canvas: the window and the tray are the app under test's.
    @MainActor
    static func point(_ canvas: XCUIElement, _ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        point(XCUIApplication(), canvas, x, y)
    }

    /// Opens a new, empty notebook from the library's New menu: a fresh library's first notebook is the Welcome
    /// notebook, whose text boxes would take a lasso tap.
    @MainActor
    static func openNewNotebook(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let new = app.descendants(matching: .any).matching(identifier: "library.new").firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 10), "no New in the library", file: file, line: line)
        new.tap()
        let notebook = app.buttons["new.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 5), "no Notebook in New", file: file, line: line)
        notebook.tap()
    }
}
