// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The Lumen notebook (`-lumen.notebook`, Debug builds): the pen tray moves only by its grip, docks at each edge or
/// floats, folds, and never takes a stroke from the page; the pen card and the inspector open. On an iPad
/// (landscape) and an iPhone. The simulator has no Apple Pencil, so finger drawing is on (PEN-04 "always").
final class LumenNotebookUITests: XCTestCase {
    @MainActor
    func testReadOnlyPageOverview() throws {
        let (app, _) = LumenNotebook.open()
        app.buttons["editor.more"].firstMatch.tap()
        let read = app.buttons["editor.readMode"].firstMatch
        XCTAssertTrue(read.waitForExistence(timeout: 5))
        read.tap()
        app.buttons["editor.inspector"].firstMatch.tap()
        app.buttons["Page"].firstMatch.tap()
        let overview = app.buttons["inspector.overview"].firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: 5))
        XCTAssertTrue(overview.isEnabled)
        for id in ["inspector.paper", "inspector.addPage"] {
            XCTAssertTrue(app.buttons[id].firstMatch.exists)
            XCTAssertFalse(app.buttons[id].firstMatch.isEnabled)
        }
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir)
                .appendingPathComponent("notebook-read-only.png"))
        }
        overview.tap()
        XCTAssertTrue(app.buttons["overview.done"].firstMatch.waitForExistence(timeout: 5))
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// With the tray floating in the middle of the page, strokes around it still reach the canvas, one each.
    @MainActor
    func testPenInputReachesTheCanvasWhileTheTrayFloats() {
        let (app, canvas) = LumenNotebook.open()
        let tray = app.otherElements["lumen.tray"].firstMatch
        let area = LumenNotebook.area(app, canvas)
        LumenNotebook.drag(app, to: LumenNotebook.at(app, area, 0.5, 0.55))
        let floating = tray.frame
        XCTAssertTrue(LumenNotebook.isNear(floating.midX, area.midX, 60), "the tray didn't float in the middle: \(floating) in \(area)")
        XCTAssertTrue(LumenNotebook.isNear(floating.midY, area.minY + 0.55 * area.height, 60),
                      "the tray didn't float where let go: \(floating) in \(area)")

        let before = LumenNotebook.strokes(canvas)
        // Far from the tray, near the top of the page.
        LumenNotebook.at(app, area, 0.15, 0.12).press(forDuration: 0.1, thenDragTo: LumenNotebook.at(app, area, 0.4, 0.15))
        XCTAssertTrue(LumenNotebook.wait(canvas, strokes: before + 1), "a stroke away from the floating tray was lost")
        // The phone tray extends beyond the paper. Start and end on the page,
        // keeping the stroke along the full part of the tray over the paper.
        let paper = LumenNotebook.area(app, canvas).insetBy(dx: 8, dy: 0)
        let left = max(floating.minX, paper.minX)
        let right = min(floating.maxX, paper.maxX)
        XCTAssertGreaterThan(right, left)
        let above = floating.minY - 24
        let origin = app.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: left, dy: above))
            .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: right, dy: above)))
        XCTAssertTrue(LumenNotebook.wait(canvas, strokes: before + 2), "a stroke beside the floating tray was lost")
        // Just below it, too.
        let below = floating.maxY + 24
        origin.withOffset(CGVector(dx: left, dy: below))
            .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: right, dy: below)))
        XCTAssertTrue(LumenNotebook.wait(canvas, strokes: before + 3), "a stroke under the floating tray was lost")
        // The tray didn't move with them: only its grip drags it.
        XCTAssertEqual(tray.frame, floating)
    }

    /// The grip docks the tray at each edge (left and right the screen's), and a tap on it folds the tray.
    @MainActor
    func testTheGripDocksAtEachEdgeAndFolds() {
        let (app, canvas) = LumenNotebook.open()
        let tray = app.otherElements["lumen.tray"].firstMatch
        for (edge, dock) in [(CGVector(dx: 0, dy: 0.5), "on the left"), (CGVector(dx: 1, dy: 0.5), "on the right"),
                             (CGVector(dx: 0.5, dy: 0), "at the top"), (CGVector(dx: 0.5, dy: 1), "at the bottom")] {
            LumenNotebook.drag(app, to: LumenNotebook.edge(app, canvas, edge))
            XCTAssertEqual(tray.value as? String, "Pen tray docked \(dock)", "\(tray.frame)")
            if edge.dy == 0.5 {
                XCTAssertGreaterThan(tray.frame.height, tray.frame.width, "a side tray stands upright")
            } else {
                XCTAssertGreaterThan(tray.frame.width, tray.frame.height)
            }
        }

        app.descendants(matching: .any)["lumen.tray.grip"].firstMatch.tap()
        let mini = app.buttons["lumen.tray.mini"].firstMatch
        XCTAssertTrue(mini.waitForExistence(timeout: 5), "the tray didn't fold")
        mini.tap()
        XCTAssertTrue(tray.waitForExistence(timeout: 5), "the tray didn't come back")
    }

    /// With the inspector open on an iPad, a tray docked on the right is drawn beside the panel, whole; the kept
    /// place stays the right edge, where it goes back once the inspector closes.
    @MainActor
    func testARightTrayMovesClearOfTheInspector() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the inspector is a panel on an iPad only")
        let (app, canvas) = LumenNotebook.open()
        let tray = app.otherElements["lumen.tray"].firstMatch
        LumenNotebook.drag(app, to: LumenNotebook.edge(app, canvas, CGVector(dx: 1, dy: 0.5)))
        XCTAssertEqual(tray.value as? String, "Pen tray docked on the right")
        // The dock value changes before the first measurement of the upright tray.
        // Only the classic editor reserves a strip when the page panel is closed.
        XCTAssertFalse(app.descendants(matching: .any)["pageStrip"].firstMatch.exists)
        let right = app.windows.firstMatch.frame.maxX - 16
        let deadline = Date().addingTimeInterval(4)
        while abs(tray.frame.maxX - right) > 1, Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
        let docked = tray.frame
        XCTAssertEqual(docked.maxX, right, accuracy: 1)
        app.buttons["editor.inspector"].firstMatch.tap()
        let panel = app.descendants(matching: .any)["inspector"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 5), "no inspector")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThanOrEqual(tray.frame.maxX, panel.frame.minX, "the tray is under the inspector: \(tray.frame), \(panel.frame)")
        XCTAssertEqual(tray.frame.size, docked.size, "the tray kept its shape")
        XCTAssertEqual(tray.value as? String, "Pen tray docked on the right", "the kept place changed")
        app.buttons["inspector.close"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(tray.frame, docked, "the tray didn't go back to the right edge")
    }

    @MainActor
    func testPortraitInspectorKeepsTheRailOutsideThePage() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Only iPad floats the inspector above the page")
        let (app, canvas) = LumenNotebook.open()
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 1.5)
        LumenNotebook.drag(app, to: LumenNotebook.edge(app, canvas, CGVector(dx: 1, dy: 0.5)))
        let tray = app.otherElements["lumen.tray"].firstMatch
        let saved = tray.frame
        let page = canvas.frame
        XCTAssertGreaterThan(saved.midX, page.midX)
        app.buttons["editor.inspector"].firstMatch.tap()
        let close = app.buttons["inspector.close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThanOrEqual(tray.frame.maxX, canvas.frame.minX + 1)
        XCTAssertEqual(canvas.frame.size, page.size)
        close.tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(tray.frame, saved)
        XCTAssertEqual(canvas.frame, page)
    }

    @MainActor
    func testActivePenOpensQuickSettingsAndPaperFillsTheWindow() {
        let (app, canvas) = LumenNotebook.open()
        let pen = app.buttons["tool.fountain"].firstMatch
        XCTAssertTrue(pen.waitForExistence(timeout: 5))
        XCTAssertEqual(canvas.frame.width, app.windows.firstMatch.frame.width, accuracy: 2)
        XCTAssertGreaterThanOrEqual(pen.frame.width, 44 - 0.01)
        if app.windows.firstMatch.frame.width >= 820 {
            let fold = app.buttons["lumen.tray.fold"].firstMatch
            XCTAssertTrue(fold.isHittable)
            XCTAssertLessThanOrEqual(fold.frame.maxX, app.otherElements["lumen.tray"].firstMatch.frame.maxX + 1)
        }
        if !pen.isSelected { pen.tap() }
        pen.tap()
        let width = app.descendants(matching: .any)["penBox.width"].firstMatch
        XCTAssertTrue(width.waitForExistence(timeout: 5))
        if UIDevice.current.userInterfaceIdiom == .phone {
            let save = app.buttons["penBox.save"].firstMatch
            XCTAssertTrue(save.isHittable)
            XCTAssertTrue(app.windows.firstMatch.frame.contains(save.frame))
        }
        app.buttons["penBox.presets"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["penBox.opacity"].firstMatch.waitForExistence(timeout: 5))
    }

    /// The pen card grows out of the tray, and the inspector shows Pen, Page and Info.
    @MainActor
    func testPenCardAndInspectorOpen() {
        let (app, _) = LumenNotebook.open()
        XCTAssertTrue(app.buttons["tool.fountain"].firstMatch.isHittable)
        let lasso = app.buttons["tool.lasso"].firstMatch
        if UIDevice.current.userInterfaceIdiom == .phone {
            // Keep the quick colors in reach when the tools need more than one screen width.
            let colors = app.buttons.matching(identifier: "tool.quickColor")
            XCTAssertEqual(colors.count, 2)
            for color in colors.allElementsBoundByIndex {
                XCTAssertTrue(color.isHittable)
                XCTAssertGreaterThanOrEqual(color.frame.width, 44 - 0.01)
                XCTAssertGreaterThanOrEqual(color.frame.height, 44 - 0.01)
            }
            // Whole tools only, none half under More (a scroll view here lost every swipe to the tools' hold gesture,
            // so Eraser and Lasso were out of reach): the favorites that do not fit are first in More tools.
            let more = app.buttons["tool.more"].firstMatch
            for id in ["tool.fountain", "tool.ballpoint", "tool.highlighter"] {
                let tool = app.buttons[id].firstMatch
                XCTAssertTrue(tool.isHittable, id)
                XCTAssertLessThanOrEqual(tool.frame.maxX, more.frame.minX + 1, "\(id) runs under More")
            }
            if !lasso.isHittable {
                more.tap()
                let tile = app.descendants(matching: .any)["moreTools.panel"].buttons["tool.lasso"].firstMatch
                XCTAssertTrue(tile.waitForExistence(timeout: 5), "Lasso is neither on the tray nor in More tools")
                tile.tap()
                XCTAssertTrue(app.descendants(matching: .any)["moreTools.panel"].firstMatch.waitForNonExistence(timeout: 5))
            }
        } else {
            XCTAssertTrue(lasso.isHittable)
        }
        app.buttons["tool.penBox"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["penBox"].firstMatch.waitForExistence(timeout: 5), "no pen card")
        // Close it, then open the inspector.
        if UIDevice.current.userInterfaceIdiom == .pad {
            app.buttons["tool.penBox"].firstMatch.tap()
        } else {
            app.swipeDown(velocity: .fast)
        }
        let inspector = app.buttons["editor.inspector"].firstMatch
        XCTAssertTrue(inspector.waitForExistence(timeout: 5), "no Inspector button")
        inspector.tap()
        XCTAssertTrue(app.descendants(matching: .any)["inspector"].firstMatch.waitForExistence(timeout: 5), "no inspector")
        app.buttons["Page"].firstMatch.tap()
        XCTAssertTrue(app.buttons["inspector.overview"].firstMatch.waitForExistence(timeout: 5), "no Page tab")
        app.buttons["Info"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Notebook info"].firstMatch.waitForExistence(timeout: 5), "no Info tab")
    }
}

/// Steps of the Lumen notebook tests.
enum LumenNotebook {
    @MainActor
    static func open(language: String = "en", extra: [String] = []) -> (XCUIApplication, XCUIElement) {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always", "-lumen.notebook"] + extra + UITestLaunch.fresh(language: language)
        UITestLaunch.silenceLogs(app)
        app.launch()
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneTabs.tab(app, "Notes").tap()
            let allNotes = app.buttons["notes.allNotes"].firstMatch
            XCTAssertTrue(allNotes.waitForExistence(timeout: 5), "All notes row not found")
            allNotes.tap()
        }
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "canvas not shown")
        XCTAssertTrue(app.otherElements["lumen.tray"].firstMatch.waitForExistence(timeout: 10), "no Lumen tray")
        return (app, canvas)
    }

    /// Drags the tray by its grip to `target` and waits for it to land.
    @MainActor
    static func drag(_ app: XCUIApplication, to target: XCUICoordinate) {
        let grip = app.descendants(matching: .any)["lumen.tray.grip"].firstMatch
        XCTAssertTrue(grip.waitForExistence(timeout: 5), "no grip")
        grip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.05, thenDragTo: target)
        // The spring settles in well under a second.
        Thread.sleep(forTimeInterval: 1.0)
    }

    static func isNear(_ a: CGFloat, _ b: CGFloat, _ tolerance: CGFloat) -> Bool { abs(a - b) <= tolerance }

    /// The part of the page on screen: the canvas element is the whole page, taller than the window.
    @MainActor
    static func area(_ app: XCUIApplication, _ canvas: XCUIElement) -> CGRect {
        let window = app.windows.firstMatch.frame
        let visible = canvas.frame.intersection(window)
        guard !visible.isEmpty else {
            XCTFail("Canvas \(canvas.frame) is outside the window \(window)")
            return window
        }
        return visible
    }

    /// A point 8 pt inside the screen's edge, `toward` (0...1 each way; 0.5 the middle of the visible page): a tray
    /// let go past the page area's edge lands on that edge (the core keeps the drop inside the page area).
    @MainActor
    static func edge(_ app: XCUIApplication, _ canvas: XCUIElement, _ toward: CGVector) -> XCUICoordinate {
        let window = app.windows.firstMatch.frame, page = area(app, canvas)
        func pick(_ t: CGFloat, _ low: CGFloat, _ high: CGFloat, _ mid: CGFloat) -> CGFloat {
            t == 0 ? low + 8 : t == 1 ? high - 8 : mid
        }
        return app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: pick(toward.dx, window.minX, window.maxX, page.midX), dy: pick(toward.dy, window.minY, window.maxY, page.midY)))
    }

    /// A point of `area` as fractions of it, in the screen's points.
    @MainActor
    static func at(_ app: XCUIApplication, _ area: CGRect, _ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: area.minX + x * area.width, dy: area.minY + y * area.height))
    }

    /// The canvas's value starts with its stroke count.
    @MainActor
    static func strokes(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        return Int(value.prefix { $0.isNumber }) ?? 0
    }

    @MainActor
    static func wait(_ canvas: XCUIElement, strokes count: Int) -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            if strokes(canvas) == count { return true }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return strokes(canvas) == count
    }
}

/// Review pictures of the Lumen notebook: the tray at the bottom with its pen card, then docked at the top, left and
/// right, and floating. Runs only when SCREENSHOT_DIR is set (TEST_RUNNER_SCREENSHOT_DIR); SCREENSHOT_THEME (light,
/// dark) and SCREENSHOT_LANGUAGE (en, ar) choose the look and name the files.
final class LumenNotebookShotsUITests: XCTestCase {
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
    func testCaptureLumenNotebook() throws {
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        let (app, canvas) = LumenNotebook.open(language: language, extra: [
            "-demo.lecture", "-ui.theme", theme, "-ui.darkPages", theme == "dark" ? "YES" : "NO",
        ])
        let pen = app.buttons["tool.fountain"].firstMatch
        XCTAssertTrue(pen.waitForExistence(timeout: 5))
        if !pen.isSelected { pen.tap() }
        XCTAssertGreaterThanOrEqual(LumenNotebook.strokes(canvas), 5, "The lecture diagram did not load")
        if pad {
            // The application crop can be portrait even in landscape. Capture the full display.
            let file = outputDir.appendingPathComponent("ipad-\(theme)-\(language)-landscape.png")
            try XCUIScreen.main.screenshot().pngRepresentation.write(to: file)
            XCUIDevice.shared.orientation = .portrait
            Thread.sleep(forTimeInterval: 1.5)
        }
        let area = LumenNotebook.area(app, canvas)
        try capture("bottom", app)
        let grip = app.descendants(matching: .any)["lumen.tray.grip"].firstMatch
        grip.tap()
        let mini = app.buttons["lumen.tray.mini"].firstMatch
        XCTAssertTrue(mini.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
        try capture("folded", app)
        mini.tap()
        XCTAssertTrue(pen.waitForExistence(timeout: 5))
        pen.tap()
        let card = app.descendants(matching: .any)["penBox.width"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.8)
        try capture("pencard", app)
        if pad { pen.tap() } else { app.buttons["penBox.done"].firstMatch.tap() }
        XCTAssertTrue(card.waitForNonExistence(timeout: 5))
        app.buttons["tool.highlighter"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 0.5)
        try capture("highlighter", app)
        pen.tap()

        for (name, edge) in [("top", CGVector(dx: 0.5, dy: 0)), ("left", CGVector(dx: 0, dy: 0.5)), ("right", CGVector(dx: 1, dy: 0.5))] {
            LumenNotebook.drag(app, to: LumenNotebook.edge(app, canvas, edge))
            try capture(name, app)
        }
        if pad {
            let tray = app.otherElements["lumen.tray"].firstMatch
            let counter = app.descendants(matching: .any)["editor.pageNumber"].firstMatch
            XCTAssertTrue(counter.waitForExistence(timeout: 5))
            let page = counter.label
            for (name, edge) in [("left", CGVector(dx: 0, dy: 0.5)), ("right", CGVector(dx: 1, dy: 0.5)),
                                 ("bottom", CGVector(dx: 0.5, dy: 1))] {
                LumenNotebook.drag(app, to: LumenNotebook.edge(app, canvas, edge))
                let saved = tray.frame
                let frame = canvas.frame
                switch name {
                case "left": XCTAssertLessThanOrEqual(saved.maxX, frame.minX + 1)
                case "right": XCTAssertGreaterThanOrEqual(saved.minX, frame.maxX - 1)
                default: XCTAssertGreaterThan(saved.width, saved.height)
                }
                app.buttons["editor.inspector"].firstMatch.tap()
                let panel = app.descendants(matching: .any)["inspector"].firstMatch
                XCTAssertTrue(panel.waitForExistence(timeout: 5))
                Thread.sleep(forTimeInterval: 1)
                XCTAssertEqual(counter.label, page)
                XCTAssertFalse(tray.frame.intersects(panel.frame))
                if name != "bottom" {
                    XCTAssertEqual(canvas.frame.size, frame.size, "The portrait inspector must float above the page")
                    if language == "ar" {
                        XCTAssertGreaterThanOrEqual(tray.frame.minX, canvas.frame.maxX - 1)
                    } else {
                        XCTAssertLessThanOrEqual(tray.frame.maxX, canvas.frame.minX + 1)
                    }
                }
                try capture("inspector-" + name, app)
                app.buttons["inspector.close"].firstMatch.tap()
                XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
                Thread.sleep(forTimeInterval: 0.8)
                XCTAssertEqual(counter.label, page)
                XCTAssertEqual(canvas.frame, frame)
                XCTAssertEqual(tray.frame, saved, "Closing the inspector must restore the " + name + " dock")
            }
        }
        LumenNotebook.drag(app, to: LumenNotebook.at(app, area, 0.5, 0.6))
        try capture("floating", app)
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let file = outputDir.appendingPathComponent("\(device)-\(theme)-\(language)-\(name).png")
        try app.screenshot().pngRepresentation.write(to: file)
    }
}
