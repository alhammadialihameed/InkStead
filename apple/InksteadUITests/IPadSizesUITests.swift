// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The editor in iPad windows narrower than the screen (HIG: Layout, Multitasking): Slide Over and a third of Split
/// View (320, compact: the tab-bar shell and the phone's bar), and a narrow regular window (700: Split View on a
/// 13-inch iPad, Stage Manager). Every bar button stays inside the window and is at least 44 pt. The app draws the
/// narrower window itself (`-ui.windowWidth`), as XCUITest can't open Split View or Slide Over.
final class IPadSizesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testTheEditorFitsSlideOver() throws {
        try editorFits(width: 320)
    }

    @MainActor
    func testTheEditorFitsANarrowRegularWindow() throws {
        try editorFits(width: 700)
    }

    /// The tray in a narrow regular window (`-tray.narrowMode more`, the default): the tools that
    /// don't fit are in More tools, whose button is inside the window and opens it.
    @MainActor
    func testTheTrayMovesToolsIntoMoreTools() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad windows")
        XCUIDevice.shared.orientation = .portrait
        let width: CGFloat = 700
        let app = XCUIApplication()
        app.launchArguments += ["-ui.windowWidth", "\(Int(width))", "-tray.narrowMode", "more"] + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        PhoneLibrary.openNotebook(app)

        let window = app.windows.firstMatch.frame
        XCTAssertEqual(window.width, width, accuracy: 0.5, "the window is not \(Int(width)) pt wide")
        let left = window.minX, right = window.maxX
        let tray = app.otherElements["toolTray"].firstMatch
        XCTAssertTrue(tray.waitForExistence(timeout: 10), "no tray")
        let more = tray.buttons["tool.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "no More tools on the tray")
        XCTAssertTrue(more.isHittable, "More tools can't be tapped")
        XCTAssertGreaterThanOrEqual(more.frame.minX, left - 0.5, "More tools starts left of the window")
        XCTAssertLessThanOrEqual(more.frame.maxX, right + 0.5, "More tools runs past the window")
        more.tap()
        XCTAssertTrue(app.descendants(matching: .any)["moreTools.panel"].firstMatch.waitForExistence(timeout: 5),
                      "More tools did not open")
        try capture("tray-more-\(Int(width))", app)
    }

    @MainActor
    private func editorFits(width: CGFloat) throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad windows")
        // Portrait, whatever an earlier test left: both widths fit an 820 pt screen.
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-ui.windowWidth", "\(Int(width))"] + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        PhoneLibrary.openNotebook(app)

        // The app's window, narrowed to `width` in the middle of the screen.
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(window.width, width, accuracy: 0.5, "the window is not \(Int(width)) pt wide")
        let left = window.minX, right = window.maxX
        let bar = app.otherElements["editor.titleBar"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 10), "no title bar")
        try capture("editor-\(Int(width))", app)

        var checked = 0
        let parts = [bar.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'editor.'")),
                     app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tool.'"))]
        for query in parts {
            // On screen by frame, not isHittable: XCUITest's hit test looks at the full screen, so in the narrowed
            // window it said "not hittable" for buttons plainly there (C4: 2 of 10). Off-screen ones (a closed panel)
            // have frames that miss the window's rows and are left out.
            for button in query.allElementsBoundByIndex where button.exists && onScreen(button.frame, in: window) {
                let frame = button.frame
                let name = button.identifier
                XCTAssertGreaterThanOrEqual(frame.minX, left - 0.5, "\(name) starts left of the \(Int(width)) pt window")
                XCTAssertLessThanOrEqual(frame.maxX, right + 0.5, "\(name) runs past the \(Int(width)) pt window")
                XCTAssertGreaterThanOrEqual(frame.width, 44 - 0.5, "\(name) is narrower than 44 pt")
                XCTAssertGreaterThanOrEqual(frame.height, 44 - 0.5, "\(name) is lower than 44 pt")
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 4, "too few bar buttons on screen to say the editor fits")

        // What doesn't fit goes into More, which opens (HIG: Toolbars).
        let more = app.buttons["editor.more"].firstMatch
        XCTAssertTrue(more.exists, "no More in the title bar")
        // By its middle, for the same hit-test reason.
        more.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.descendants(matching: .any)["editor.moreMenu"].firstMatch.waitForExistence(timeout: 5), "More did not open")
    }

    /// A frame that is shown: not empty, and level with the window (its top and bottom inside the window's).
    private func onScreen(_ frame: CGRect, in window: CGRect) -> Bool {
        !frame.isEmpty && frame.minY >= window.minY - 0.5 && frame.maxY <= window.maxY + 0.5
            && frame.maxX > window.minX - 200 && frame.minX < window.maxX + 200
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "ipad-sizes-\(name)"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
