// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The editor's own parts at the largest text size and in Arabic (Phase 4, HIG Typography and
/// Right to left): the title bar and its More menu, the tool tray and its options, More tools,
/// the pen settings, the shapes panel and the page menu. Nothing is cut off, no two controls overlap, every control is at least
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
        if !PhoneLibrary.usesTabletShell(app) {
            // The Notes tab by its symbol (its title follows the language), All notes scrolled into view (at
            // this text size it can be below the fold on the Duo's short cover), the notebook, its canvas.
            PhoneLibrary.openNotebook(app)
            return app
        }
        let notebook = app.buttons.matching(identifier: "library.notebook").firstMatch
        // Generous: under load the library takes longer to fill.
        XCTAssertTrue(notebook.waitForExistence(timeout: 40), "no notebook in All notes")
        notebook.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 30), "canvas not shown")
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// A tappable control: its id (or label), frame and whether it is a slider.
    struct Target {
        var id: String
        var frame: CGRect
        var slider: Bool
    }

    /// The tappable controls among `query`. A segment of a system segmented control, or a button
    /// of a system navigation bar (frames in `system`), counts like a slider: the system sets its
    /// height and its hit area.
    private func targets(_ query: XCUIElementQuery, system: [CGRect] = []) -> [Target] {
        let screen = XCUIApplication().windows.firstMatch.frame
        return query.allElementsBoundByIndex.compactMap { control in
            guard control.exists else { return nil }
            // Off screen first: below the fold of a scrolling sheet a control has no activation point, and asking
            // isHittable then fails the test instead of answering no (train 6 part 8, iPhone: Pen box Save at AX5).
            let frame = control.frame
            guard frame.width > 0, frame.height > 0, screen.isEmpty || screen.intersects(frame) else { return nil }
            guard control.isHittable else { return nil }
            let segment = system.contains { abs($0.minX - frame.minX) < 1 && abs($0.minY - frame.minY) < 1
                && abs($0.width - frame.width) < 1 && abs($0.height - frame.height) < 1 }
            return Target(id: control.identifier.isEmpty ? control.label : control.identifier, frame: frame,
                          slider: control.elementType == .slider || segment)
        }
    }

    enum Scrolls { case no, horizontally, vertically }

    /// Each control inside `bounds` and at least 44 pt each way; no two overlapping. Where the
    /// container scrolls, a control may be cut off along that direction, never across it. A
    /// slider is checked for its width only: the system's thumb has a hit area of its own. Round
    /// controls (`round`) overlap only when their circles do.
    private func assertLaidOut(_ items: [Target], in bounds: CGRect, _ name: String, scrolls: Scrolls = .no,
                               round: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(items.isEmpty, "\(name): no controls found", file: file, line: line)
        let edge = bounds.insetBy(dx: -0.5, dy: -0.5)
        for item in items {
            let frame = item.frame
            let across = scrolls != .horizontally ? (frame.minX >= edge.minX && frame.maxX <= edge.maxX) : true
            let along = scrolls != .vertically ? (frame.minY >= edge.minY && frame.maxY <= edge.maxY) : true
            XCTAssertTrue(across && along, "\(name): \(item.id) is cut off: \(frame) in \(bounds)", file: file, line: line)
            let size = item.slider ? frame.width : min(frame.width, frame.height)
            XCTAssertGreaterThanOrEqual(size, 44 - 0.5, "\(name): \(item.id) is \(frame.size) pt", file: file, line: line)
        }
        for i in items.indices {
            for j in items.indices where j > i {
                let (a, b) = (items[i].frame, items[j].frame)
                // The same control twice (a button and its label), or one inside the other.
                if a.contains(b) || b.contains(a) { continue }
                let overlap: Bool
                if round {
                    let distance = hypot(a.midX - b.midX, a.midY - b.midY)
                    overlap = distance < (min(a.width, a.height) + min(b.width, b.height)) / 2 - 1
                } else {
                    let both = a.intersection(b)
                    overlap = both.width > 1 && both.height > 1
                }
                XCTAssertFalse(overlap, "\(name): \(items[i].id) and \(items[j].id) overlap: \(a) and \(b)", file: file, line: line)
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
        // The segments of the eraser's and the lasso's pickers, by the pickers' ids: XCUITest
        // doesn't always type a SwiftUI picker as a segmented control.
        let pickers = tray.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier IN %@", ["eraser.mode", "lasso.mode"]))
            .allElementsBoundByIndex.map(\.frame)
        let segments = tray.segmentedControls.buttons.allElementsBoundByIndex.map(\.frame)
            + tray.buttons.allElementsBoundByIndex.map(\.frame).filter { frame in
                pickers.contains { $0.insetBy(dx: -0.5, dy: -0.5).contains(frame) && $0 != frame }
            }
        assertLaidOut(targets(tray.buttons, system: segments), in: shown, "\(name) tray", scrolls: isPad ? .horizontally : .no)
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
            assertLaidOut(targets(fan), in: window(app), "\(name) fan", round: true)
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
        // Any of its controls: at the largest sizes the colors are a lazy grid, and the wheel at
        // its end is made only once scrolled to.
        let controls = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'penBox.'"))
        XCTAssertTrue(controls.firstMatch.waitForExistence(timeout: 5), "the pen settings did not open")
        Thread.sleep(forTimeInterval: 0.8)
        // A popover on an iPad, a sheet that scrolls on an iPhone.
        assertLaidOut(targets(controls), in: window(app), "pen settings", scrolls: isPad ? .no : .vertically)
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
            // The panel scrolls.
            assertLaidOut(targets(shapes), in: window(app), "\(name) shapes", scrolls: .vertically)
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
        // The sheet's list scrolls.
        assertLaidOut(targets(rows), in: window(app), "page menu", scrolls: .vertically)
    }

    /// Page order follows the notebook, not the app's language (UI-08.6): in Arabic a right-to-left notebook has
    /// page 1 on the right of page 2 in the overview, and a left-to-right one keeps page 1 on the left.
    @MainActor
    func testTheOverviewKeepsTheNotebooksPageOrderInArabic() throws {
        // The sample notebook made under Arabic is written right to left (E4, by hand): page 1 on the right. Set to
        // left to right in Notebook settings, page 1 is on the left while the app stays in Arabic.
        let app = openNotebook([], language: "ar")
        try checkOverviewOrder(app, pageOneOnTheLeft: false, "a right-to-left notebook")
        openMenuRow(app, "editor.more.settings")
        let ltr = element(app, "notebookSettings.direction.ltr")
        XCTAssertTrue(ltr.waitForExistence(timeout: 5), "no writing direction in Notebook settings")
        var tries = 0
        while !ltr.isHittable, tries < 6 {
            app.swipeUp(velocity: .slow)
            tries += 1
        }
        ltr.tap()
        let close = element(app, "notebookSettings.close")
        if close.waitForExistence(timeout: 3) { close.tap() }
        try checkOverviewOrder(app, pageOneOnTheLeft: true, "a left-to-right notebook")
    }

    /// Opens the page overview from More, checks pages 1 and 2 in a row, and closes it again.
    @MainActor
    private func checkOverviewOrder(_ app: XCUIApplication, pageOneOnTheLeft: Bool, _ name: String) throws {
        openMenuRow(app, "editor.overview")
        let first = element(app, "overview.page.1"), second = element(app, "overview.page.2")
        XCTAssertTrue(first.waitForExistence(timeout: 5) && second.exists, "\(name): the overview did not open")
        XCTAssertLessThan(abs(first.frame.midY - second.frame.midY), 4, "\(name): pages 1 and 2 are not in one row")
        if pageOneOnTheLeft {
            XCTAssertLessThan(first.frame.midX, second.frame.midX, "\(name): page 1 is not on the left")
        } else {
            XCTAssertGreaterThan(first.frame.midX, second.frame.midX, "\(name): page 1 is not on the right")
        }
        // The overview's Done; else back to the page by tapping the page that is open.
        let done = app.buttons.matching(NSPredicate(format: "identifier == %@", "overview.done")).firstMatch
        if done.exists, done.isHittable { done.tap() } else { first.tap() }
        XCTAssertTrue(element(app, "editor.canvas").waitForExistence(timeout: 5), "\(name): the overview did not close")
    }

    /// A row of the editor's More menu, scrolled into view.
    @MainActor
    private func openMenuRow(_ app: XCUIApplication, _ id: String) {
        element(app, "editor.more").tap()
        let row = app.buttons[id].firstMatch
        let menu = element(app, "editor.moreMenu")
        var tries = 0
        while !row.isHittable, tries < 8, menu.exists {
            menu.swipeUp(velocity: .slow)
            tries += 1
        }
        XCTAssertTrue(row.isHittable, "no \(id) in More")
        row.tap()
    }

    // MARK: The title bar, its More menu, the tool options

    /// The title bar doesn't grow at the largest sizes (HIG Typography: bars keep their height
    /// and show the large content viewer); its buttons stay whole, 44 pt and apart, and in Arabic
    /// Back is on the right. On an iPad in landscape too, where the bar holds the most.
    @MainActor
    func testTheTitleBarAtTheLargestTextSizeAndInArabic() {
        for (arguments, language, name) in [(Self.largest, "en", "largest text"), ([String](), "ar", "Arabic")] {
            let app = openNotebook(arguments, language: language)
            checkTitleBar(app, name, mirrored: language == "ar")
            if isPad {
                XCUIDevice.shared.orientation = .landscapeLeft
                Thread.sleep(forTimeInterval: 1.5)
                checkTitleBar(app, "\(name), landscape", mirrored: language == "ar")
                XCUIDevice.shared.orientation = .portrait
            }
            app.terminate()
        }
    }

    @MainActor
    private func checkTitleBar(_ app: XCUIApplication, _ name: String, mirrored: Bool) {
        let bar = element(app, "editor.titleBar")
        XCTAssertTrue(bar.waitForExistence(timeout: 10), "\(name): no title bar")
        assertLaidOut(targets(bar.buttons), in: bar.frame.intersection(window(app)), "\(name) title bar")
        // The title and its context line stay inside the 60 pt bar, one line each (Phase 5: at AX5 they wrapped
        // over the status bar and the page).
        for id in ["editor.title", "editor.pageNumber"] {
            let text = app.staticTexts[id].firstMatch
            XCTAssertTrue(text.exists, "\(name): no \(id)")
            XCTAssertGreaterThanOrEqual(text.frame.minY, bar.frame.minY - 0.5, "\(name): \(id) above the bar: \(text.frame)")
            XCTAssertLessThanOrEqual(text.frame.maxY, bar.frame.maxY + 0.5, "\(name): \(id) below the bar: \(text.frame)")
        }
        let back = element(app, "editor.back"), more = element(app, "editor.more")
        XCTAssertTrue(back.exists && more.exists, "\(name): no Back or More")
        if mirrored {
            XCTAssertGreaterThan(back.frame.midX, more.frame.midX, "\(name): Back is not on the right")
        } else {
            XCTAssertLessThan(back.frame.midX, more.frame.midX, "\(name): Back is not on the left")
        }
    }

    /// The editor's More menu: a popover on an iPad, a sheet on an iPhone; its list scrolls.
    @MainActor
    func testTheEditorMenuAtTheLargestTextSize() {
        let app = openNotebook(Self.largest)
        element(app, "editor.more").tap()
        let menu = element(app, "editor.moreMenu")
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "the More menu did not open")
        Thread.sleep(forTimeInterval: 0.8)
        let bar = menu.navigationBars.buttons.allElementsBoundByIndex.map(\.frame)
        let rows = targets(menu.buttons, system: bar) + targets(menu.switches)
        assertLaidOut(rows, in: menu.frame.intersection(window(app)), "More menu", scrolls: .vertically)
    }

    /// The eraser's, the lasso's and the tape's options in an iPad's tray, at the largest size
    /// and in Arabic (where the eraser's modes sit right of its filter).
    @MainActor
    func testTheToolOptionsAtTheLargestTextSizeAndInArabic() throws {
        try XCTSkipIf(!isPad, "the iPad's tray holds the tool options")
        for (arguments, language, name) in [(Self.largest, "en", "largest text"), ([String](), "ar", "Arabic")] {
            let app = openNotebook(arguments, language: language)
            app.buttons["tool.eraser"].firstMatch.tap()
            let mode = element(app, "eraser.mode"), filter = element(app, "eraser.filter")
            XCTAssertTrue(mode.waitForExistence(timeout: 5), "\(name): no eraser options")
            checkTray(app, "\(name) eraser")
            if language == "ar" {
                XCTAssertGreaterThan(mode.frame.midX, filter.frame.midX, "\(name): the eraser options are not mirrored")
            } else {
                XCTAssertLessThan(mode.frame.midX, filter.frame.midX, "\(name): the eraser options are out of order")
            }
            app.buttons["tool.lasso"].firstMatch.tap()
            XCTAssertTrue(element(app, "lasso.filter").waitForExistence(timeout: 5), "\(name): no lasso options")
            checkTray(app, "\(name) lasso")
            app.buttons["tool.more"].firstMatch.tap()
            let tape = MoreToolsPanel.tile(app, "tool.tape")
            XCTAssertTrue(tape.waitForExistence(timeout: 5), "\(name): no Tape in More tools")
            tape.tap()
            XCTAssertTrue(element(app, "tape.options").waitForExistence(timeout: 5), "\(name): no tape options")
            Thread.sleep(forTimeInterval: 0.5)
            checkTray(app, "\(name) tape")
            app.terminate()
        }
    }
}

// MARK: - Phase 5: the M12 panels in Arabic

extension LargeTextRTLUITests {
    /// The M12 panels mirror in Arabic and fit at the largest text size: Listen in the notebook's side panel (Close on
    /// the right, the play button's row right to left) and Save this web page (Save on the left, Cancel on the right).
    @MainActor
    func testTheM12PanelsInArabicAtTheLargestTextSize() {
        let app = openNotebook(Self.largest, language: "ar")
        let more = app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "no More in the notebook")
        more.tap()
        let listen = app.buttons["editor.listen"].firstMatch
        XCTAssertTrue(listen.waitForExistence(timeout: 5), "no Listen in More")
        listen.tap()
        let panel = app.descendants(matching: .any)["listen.panel"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 5), "Listen did not open")
        let close = app.buttons["listen.close"].firstMatch
        let play = app.buttons["listen.play"].firstMatch
        let save = app.buttons["listen.save"].firstMatch
        XCTAssertTrue(close.exists && play.exists, "Listen's controls are missing")
        // Cancellation sits at the leading edge: the right in Arabic.
        XCTAssertGreaterThan(close.frame.midX, panel.frame.midX, "Close is not on the right in Arabic")
        // Every control reachable at the largest size: on screen, or reached by scrolling the panel.
        for _ in 0..<4 where !save.isHittable { panel.swipeUp(velocity: .slow) }
        XCTAssertTrue(save.isHittable, "Save as recording cannot be reached at the largest text size")
        close.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5))

        // Save this web page, from the library.
        app.buttons["editor.back"].firstMatch.tap()
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showAllNotes(app)
        } else {
            PhoneLibrary.showNotes(app)
            app.buttons["notes.allNotes"].firstMatch.tap()
        }
        // By its id or its Arabic words: in New's nested More the id isn't always exposed (M12d).
        LibraryTestSteps.newItem(app, "new.webPage").tap()
        let saveWeb = app.buttons["web.save"].firstMatch
        XCTAssertTrue(saveWeb.waitForExistence(timeout: 5), "Save this web page did not open")
        let window = app.windows.firstMatch.frame
        // The confirmation is trailing: the left in Arabic.
        XCTAssertLessThan(saveWeb.frame.midX, window.midX, "Save is not on the left in Arabic")
        let remember = app.descendants(matching: .any)["web.remember"].firstMatch
        let choice = app.descendants(matching: .any)["web.choice"].firstMatch
        // The form scrolled from its part above the keyboard: the choice cards can sit under it themselves (M12f).
        let form = app.collectionViews.containing(NSPredicate(format: "identifier == 'web.choice'")).firstMatch
        for _ in 0..<10 where !remember.isHittable {
            if form.exists {
                form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
                    .press(forDuration: 0.1, thenDragTo: form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)))
            } else {
                choice.swipeUp(velocity: .slow)
            }
        }
        XCTAssertTrue(remember.isHittable, "Remember my choice cannot be reached at the largest text size")
    }
}
