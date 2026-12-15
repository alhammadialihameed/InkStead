// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The whiteboard page with its Lumen chrome (`-lumen.whiteboard`, Debug builds): a new whiteboard shows the empty
/// board, the zoom pill with Fit, the glass minimap and the notebook's pen tray; the first stroke puts the empty board
/// away. In portrait (a landscape iPad's screen comes out turned on this simulator, AccessibilityUITests). The
/// simulator has no Apple Pencil, so finger drawing is on.
final class LumenWhiteboardUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testObjectOnlyBoardHasContentAfterInsertionAndRotation() {
        let (app, _) = LumenWhiteboard.open()
        LumenWhiteboard.insert(app, id: "insert.sticky")
        let empty = app.descendants(matching: .any)["whiteboard.empty"].firstMatch
        let map = app.descendants(matching: .any)["canvas.minimap"].firstMatch
        XCTAssertTrue(empty.waitForNonExistence(timeout: 5))
        XCTAssertTrue(map.waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(map.waitForExistence(timeout: 5))
        XCTAssertFalse(empty.exists)
    }

    @MainActor
    func testLassoOptionsLeaveZoomAndMinimapAccessible() {
        let (app, canvas) = LumenWhiteboard.open()
        LumenWhiteboard.scribble(app, canvas)
        app.buttons["tool.lasso"].firstMatch.tap()
        let elements = app.descendants(matching: .any)
        let options = elements["toolOptions"].firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 5))
        for id in ["whiteboard.zoom", "canvas.minimap"] {
            let item = elements[id].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), id)
            XCTAssertTrue(item.isHittable, id)
            XCTAssertFalse(item.frame.intersects(options.frame), id)
        }
    }

    @MainActor
    func testExportBoard() {
        let (app, canvas) = LumenWhiteboard.open()
        LumenWhiteboard.scribble(app, canvas)
        LumenWhiteboard.exportSheet(app)
        app.buttons["Visible area"].firstMatch.tap()
        app.buttons["PDF"].firstMatch.tap()
        app.buttons["export.action"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["export.share"].firstMatch.waitForExistence(timeout: 15))
    }

    @MainActor
    func testANewBoardHasItsLumenChrome() {
        let (app, canvas) = LumenWhiteboard.open()
        let element = { (id: String) in app.descendants(matching: .any)[id].firstMatch }
        XCTAssertTrue(element("whiteboard.empty").waitForExistence(timeout: 5), "no empty board")
        XCTAssertTrue(element("whiteboard.zoom").exists, "no zoom in the pill")
        XCTAssertTrue(app.buttons["canvas.fitContent"].firstMatch.exists, "no Fit the board")
        XCTAssertFalse(element("canvas.minimap").exists, "an empty board has nothing to map")
        XCTAssertTrue(element("lumen.tray").exists, "not the notebook's Lumen tray")
        XCTAssertFalse(element("editor.pagePill").exists, "a whiteboard is one page: no page pill")
        XCTAssertFalse(element("editor.pages").exists)
        XCTAssertFalse(element("editor.pageNumber").exists)
        XCTAssertFalse(element("editor.bookmark").exists)
        XCTAssertTrue(element("tool.lasso").exists)
        LumenWhiteboard.assertTheEmptyBoardIsAboveTheCorner(app)

        LumenWhiteboard.scribble(app, canvas)
        XCTAssertTrue(element("whiteboard.empty").waitForNonExistence(timeout: 5), "the empty board stayed after a stroke")
        XCTAssertTrue(element("canvas.minimap").waitForExistence(timeout: 5), "no minimap once the board has strokes")
        app.buttons["canvas.fitContent"].firstMatch.tap()
        XCTAssertTrue(element("whiteboard.zoom").exists)
    }
}

extension LumenWhiteboardUITests {
    /// At the largest text size the empty board's lines still end above the zoom pill.
    @MainActor
    func testTheEmptyBoardStaysClearOfTheZoomAtTheLargestTextSize() {
        let (app, _) = LumenWhiteboard.open(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(app.descendants(matching: .any)["whiteboard.empty"].firstMatch.waitForExistence(timeout: 5), "no empty board")
        LumenWhiteboard.assertTheEmptyBoardIsAboveTheCorner(app)
    }
}

enum LumenWhiteboard {
    /// The empty board's text ends above the zoom pill: the corner never covers it.
    @MainActor
    static func assertTheEmptyBoardIsAboveTheCorner(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let empty = app.descendants(matching: .any)["whiteboard.empty"].firstMatch
        let fit = app.buttons["canvas.fitContent"].firstMatch
        XCTAssertTrue(empty.exists && fit.exists, file: file, line: line)
        XCTAssertLessThanOrEqual(empty.frame.maxY, fit.frame.minY + 1,
                                 "the zoom pill covers the empty board: \(empty.frame) over \(fit.frame)", file: file, line: line)
    }

    /// Launches with the whiteboard flag and opens a new whiteboard from All notes.
    @MainActor
    static func open(language: String = "en", theme: String? = nil, extra: [String] = []) -> (XCUIApplication, XCUIElement) {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always", "-lumen.whiteboard"] + UITestLaunch.fresh(language: language)
            + (theme.map { ["-ui.theme", $0] } ?? []) + extra
        UITestLaunch.silenceLogs(app)
        app.launch()
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneTabs.tab(app, 1).tap()
            let allNotes = app.buttons["notes.allNotes"].firstMatch
            XCTAssertTrue(allNotes.waitForExistence(timeout: 5), "All notes row not found")
            allNotes.tap()
        }
        LibraryTestSteps.newItem(app, "new.whiteboard").tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "board not shown")
        XCTAssertTrue(app.otherElements["lumen.tray"].firstMatch.waitForExistence(timeout: 10), "no Lumen tray")
        return (app, canvas)
    }

    @MainActor
    static func insert(_ app: XCUIApplication, id: String) {
        app.buttons["tool.more"].firstMatch.tap()
        let tile = MoreToolsPanel.tile(app, id)
        XCTAssertTrue(tile.isHittable)
        tile.tap()
        XCTAssertTrue(app.descendants(matching: .any)["moreTools.panel"].firstMatch.waitForNonExistence(timeout: 5))
    }

    @MainActor
    static func exportSheet(_ app: XCUIApplication) {
        // A portrait iPad can put Export in More just like a phone.
        let share = app.buttons["editor.share"].firstMatch
        let direct = share.exists && share.isHittable
        (direct ? share : app.buttons["editor.more"].firstMatch).tap()
        let item = app.buttons[direct ? "editor.share.exportPage" : "editor.exportThisPage"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.tap()
        XCTAssertTrue(app.buttons["export.action"].firstMatch.waitForExistence(timeout: 5))
    }

    /// A few strokes in the upper half of the visible board.
    @MainActor
    static func scribble(_ app: XCUIApplication, _ canvas: XCUIElement) {
        let area = canvas.frame.intersection(app.windows.firstMatch.frame)
        let origin = app.coordinate(withNormalizedOffset: .zero)
        func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
            origin.withOffset(CGVector(dx: area.minX + x * area.width, dy: area.minY + y * area.height))
        }
        for (from, to) in [((0.2, 0.25), (0.45, 0.3)), ((0.5, 0.22), (0.75, 0.32)), ((0.3, 0.4), (0.65, 0.42))] {
            at(from.0, from.1).press(forDuration: 0.1, thenDragTo: at(to.0, to.1))
        }
    }
}

/// Review pictures of the Lumen whiteboard: an empty board, then the same board with a few strokes. Runs only when
/// SCREENSHOT_DIR is set (TEST_RUNNER_SCREENSHOT_DIR); SCREENSHOT_THEME (light, dark) and SCREENSHOT_LANGUAGE (en, ar)
/// choose the look and name the files.
final class LumenWhiteboardShotsUITests: XCTestCase {
    private var outputDir: URL!
    private var theme = "light"
    private var language = "en"

    override func setUpWithError() throws {
        continueAfterFailure = false
        let environment = ProcessInfo.processInfo.environment
        guard let dir = environment["SCREENSHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("SCREENSHOT_DIR is not set: review pictures only")
        }
        outputDir = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        theme = environment["SCREENSHOT_THEME"] ?? "light"
        language = environment["SCREENSHOT_LANGUAGE"] ?? "en"
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testCaptureBoardExport() throws {
        let (app, canvas) = LumenWhiteboard.open(language: language, theme: theme)
        LumenWhiteboard.scribble(app, canvas)
        LumenWhiteboard.exportSheet(app)
        try capture("4-board-export", app)
    }

    @MainActor
    func testCaptureLumenWhiteboard() throws {
        let (app, canvas) = LumenWhiteboard.open(language: language, theme: theme)
        _ = app.descendants(matching: .any)["whiteboard.empty"].firstMatch.waitForExistence(timeout: 5)
        sleep(1)
        try capture("1-empty", app)
        LumenWhiteboard.scribble(app, canvas)
        sleep(1)
        try capture("2-board", app)
        LumenWhiteboard.insert(app, id: "insert.sticky")
        LumenWhiteboard.insert(app, id: "insert.frame")
        app.buttons["canvas.fitContent"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["canvas.minimap"].firstMatch.waitForExistence(timeout: 5))
        try capture("2-board-frame-note", app)
        let zoom = app.descendants(matching: .any)["whiteboard.zoom"].firstMatch
        let previous = zoom.value as? String
        app.buttons["whiteboard.zoomIn"].firstMatch.tap()
        // The label follows the animated zoom: wait for it rather than read it at once.
        let zoomed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in zoom.value as? String != previous }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [zoomed], timeout: 5), .completed, "Zoom in left the zoom at \(previous ?? "")")
        zoom.tap()
        try capture("3-zoom", app)
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let look = language == "ar" ? "ar-\(theme)" : theme
        let file = outputDir.appendingPathComponent("\(device)-\(look)-\(name).png")
        try app.screenshot().pngRepresentation.write(to: file)
    }
}
