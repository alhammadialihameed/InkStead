// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The editor's own parts at the largest text size and in Arabic (Phase 4, HIG Typography and
/// Right to left): the tool tray and its options, More tools, the pen settings, the shapes panel
/// and the page menu. Nothing is cut off, no two controls overlap, every control is at least
/// 44 pt each way, and in Arabic the order is mirrored. The library and settings are checked
/// elsewhere.
final class LargeTextRTLUITests: XCTestCase {
    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    override func setUp() {
        continueAfterFailure = true
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// The sample notebook, open, at `arguments` and in `language`.
    @MainActor
    private func openNotebook(_ arguments: [String] = [], language: String = "en") -> XCUIApplication {
        if isPad { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(language: language) + arguments
        UITestLaunch.silenceLogs(app)
        app.launch()
        if !isPad {
            // The Notes tab by its symbol: its title follows the language.
            let notes = app.tabBars.buttons["book.closed"].firstMatch
            if notes.waitForExistence(timeout: 10) { notes.tap() }
            let all = app.buttons["notes.allNotes"].firstMatch
            if all.waitForExistence(timeout: 5) { all.tap() }
        }
        let notebook = app.buttons.matching(identifier: "library.notebook").firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 30), "canvas not shown")
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// The tappable controls among `query`, by id (or label) and frame.
    private func targets(_ query: XCUIElementQuery) -> [(String, CGRect)] {
        query.allElementsBoundByIndex.compactMap { control in
            guard control.exists, control.isHittable else { return nil }
            let frame = control.frame
            guard frame.width > 0, frame.height > 0 else { return nil }
            return (control.identifier.isEmpty ? control.label : control.identifier, frame)
        }
    }

    enum Scrolls { case no, horizontally, vertically }

    /// Each control inside `bounds` and at least 44 pt each way; no two overlapping. Where the
    /// container scrolls, a control may be cut off along that direction, never across it.
    private func assertLaidOut(_ items: [(String, CGRect)], in bounds: CGRect, _ name: String, scrolls: Scrolls = .no,
                               file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(items.isEmpty, "\(name): no controls found", file: file, line: line)
        let edge = bounds.insetBy(dx: -0.5, dy: -0.5)
        for (id, frame) in items {
            let across = scrolls != .horizontally ? (frame.minX >= edge.minX && frame.maxX <= edge.maxX) : true
            let along = scrolls != .vertically ? (frame.minY >= edge.minY && frame.maxY <= edge.maxY) : true
            XCTAssertTrue(across && along, "\(name): \(id) is cut off: \(frame) in \(bounds)", file: file, line: line)
            XCTAssertGreaterThanOrEqual(min(frame.width, frame.height), 44 - 0.5,
                                        "\(name): \(id) is \(frame.size) pt", file: file, line: line)
        }
        for i in items.indices {
            for j in items.indices where j > i {
                let (a, b) = (items[i].1, items[j].1)
                // The same control twice (a button and its label), or one inside the other.
                if a.contains(b) || b.contains(a) { continue }
                let both = a.intersection(b)
                XCTAssertFalse(both.width > 1 && both.height > 1,
                               "\(name): \(items[i].0) and \(items[j].0) overlap: \(a) and \(b)", file: file, line: line)
            }
        }
    }

    private func window(_ app: XCUIApplication) -> CGRect { app.windows.firstMatch.frame }

    private func tray(_ app: XCUIApplication) -> XCUIElement {
        element(app, isPad ? "toolTray" : "phoneTray")
    }

    @MainActor
    private func checkTray(_ app: XCUIApplication, _ name: String) {
        let tray = tray(app)
        XCTAssertTrue(tray.waitForExistence(timeout: 10), "\(name): no tool tray")
        let shown = tray.frame.intersection(window(app))
        assertLaidOut(targets(tray.buttons), in: shown, "\(name) tray", scrolls: isPad ? .horizontally : .no)
        let options = element(app, "toolOptions")
        if options.exists {
            assertLaidOut(targets(options.buttons), in: options.frame.intersection(window(app)), "\(name) tool options")
        }
    }

    // MARK: The tool tray

    @MainActor
    func testTheTrayAtTheLargestTextSize() {
        let app = openNotebook(Self.largest)
        checkTray(app, "largest text")
    }

    @MainActor
    func testTheTrayInArabicIsMirrored() {
        let app = openNotebook(language: "ar")
        checkTray(app, "Arabic")
        // The tools start at the right: the first one is right of the slot for more.
        if isPad {
            let first = element(app, "tool.ballpoint"), more = element(app, "tool.more")
            XCTAssertTrue(first.exists && more.exists, "the tray's tools are missing")
            XCTAssertGreaterThan(first.frame.midX, more.frame.midX, "the tray is not mirrored")
        } else {
            let fan = element(app, "tool.fan"), more = element(app, "tool.moreTools")
            XCTAssertTrue(fan.exists && more.exists, "the phone tray's tools are missing")
            XCTAssertGreaterThan(fan.frame.midX, more.frame.midX, "the phone tray is not mirrored")
        }
    }

    /// The phone's tool fan: an arc over the pen button, from the leading side to the trailing.
    @MainActor
    func testTheToolFanAtTheLargestTextSizeAndInArabic() throws {
        try XCTSkipIf(isPad, "the phone's tool fan")
        for (arguments, language, name) in [(Self.largest, "en", "largest text"), ([String](), "ar", "Arabic")] {
            let app = openNotebook(arguments, language: language)
            element(app, "tool.fan").tap()
            let first = element(app, "tool.ballpoint"), last = element(app, "tool.lasso")
            XCTAssertTrue(first.waitForExistence(timeout: 5), "\(name): the fan did not open")
            Thread.sleep(forTimeInterval: 0.6)
            let fan = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tool.' AND NOT identifier IN %@",
                                                       ["tool.fan", "tool.penBox", "tool.width", "tool.moreTools"]))
            assertLaidOut(targets(fan), in: window(app), "\(name) fan")
            if last.exists {
                if language == "ar" {
                    XCTAssertGreaterThan(first.frame.midX, last.frame.midX, "the fan is not mirrored: the first tool is not at the right")
                } else {
                    XCTAssertLessThan(first.frame.midX, last.frame.midX, "the fan's first tool is not at the left")
                }
            }
            app.terminate()
        }
    }

    // MARK: More tools

    @MainActor
    private func checkMoreTools(_ app: XCUIApplication, _ name: String, mirrored: Bool = false) {
        app.buttons[isPad ? "tool.more" : "tool.moreTools"].firstMatch.tap()
        let panel = element(app, "moreTools.panel")
        XCTAssertTrue(panel.waitForExistence(timeout: 5), "\(name): More tools did not open")
        Thread.sleep(forTimeInterval: 0.8)
        if mirrored {
            // The first tile of a row is at the right.
            let first = element(app, "tool.calligraphy"), second = element(app, "tool.softpaint")
            XCTAssertTrue(first.exists && second.exists, "\(name): the pens are missing from More tools")
            if abs(first.frame.midY - second.frame.midY) < 1 {
                XCTAssertGreaterThan(first.frame.midX, second.frame.midX, "More tools is not mirrored")
            }
        }
        let bounds = panel.frame.intersection(window(app))
        assertLaidOut(targets(panel.buttons), in: bounds, "\(name) More tools, top", scrolls: .vertically)
        panel.swipeUp(velocity: .slow)
        Thread.sleep(forTimeInterval: 0.8)
        assertLaidOut(targets(panel.buttons), in: bounds, "\(name) More tools, scrolled", scrolls: .vertically)
    }

    @MainActor
    func testMoreToolsAtTheLargestTextSize() {
        let app = openNotebook(Self.largest)
        checkMoreTools(app, "largest text")
    }

    @MainActor
    func testMoreToolsInArabicIsMirrored() {
        let app = openNotebook(language: "ar")
        checkMoreTools(app, "Arabic", mirrored: true)
    }

    // MARK: Pen settings, shapes, the page menu

    @MainActor
    func testThePenSettingsAtTheLargestTextSize() {
        let app = openNotebook(Self.largest)
        let pens = element(app, "tool.penBox")
        XCTAssertTrue(pens.waitForExistence(timeout: 5), "no pen settings button")
        pens.tap()
        let wheel = element(app, "penBox.wheel")
        XCTAssertTrue(wheel.waitForExistence(timeout: 5), "the pen settings did not open")
        Thread.sleep(forTimeInterval: 0.8)
        let controls = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'penBox.'"))
        assertLaidOut(targets(controls), in: window(app), "pen settings")
    }

    @MainActor
    func testTheShapesPanelAtTheLargestTextSizeAndInArabic() {
        for (arguments, language, name) in [(Self.largest, "en", "largest text"), ([String](), "ar", "Arabic")] {
            let app = openNotebook(arguments, language: language)
            app.buttons[isPad ? "tool.more" : "tool.moreTools"].firstMatch.tap()
            let shape = MoreToolsPanel.tile(app, "tool.shape")
            XCTAssertTrue(shape.waitForExistence(timeout: 5), "\(name): no Shapes in More tools")
            shape.tap()
            let first = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'shape.'")).firstMatch
            XCTAssertTrue(first.waitForExistence(timeout: 5), "\(name): the shapes panel did not open")
            Thread.sleep(forTimeInterval: 0.8)
            let shapes = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'shape.'"))
            assertLaidOut(targets(shapes), in: window(app), "\(name) shapes")
            app.terminate()
        }
    }

    /// The page menu as a sheet on an iPhone (on an iPad it is the system's own menu).
    @MainActor
    func testThePageMenuAtTheLargestTextSize() throws {
        try XCTSkipIf(isPad, "the iPhone's page menu sheet")
        let app = openNotebook(Self.largest)
        element(app, "editor.more").tap()
        let overview = app.buttons["editor.overview"].firstMatch
        let menu = element(app, "editor.moreMenu")
        var tries = 0
        while !overview.isHittable, tries < 8, menu.exists {
            menu.swipeUp(velocity: .slow)
            tries += 1
        }
        overview.tap()
        let page = element(app, "overview.page.1")
        XCTAssertTrue(page.waitForExistence(timeout: 5), "the overview did not open")
        page.press(forDuration: 1.0)
        XCTAssertTrue(element(app, "pageMenu.sheet").waitForExistence(timeout: 5), "the page menu did not open")
        Thread.sleep(forTimeInterval: 0.8)
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pageMenu.'"))
        assertLaidOut(targets(rows), in: window(app), "page menu")
    }
}
