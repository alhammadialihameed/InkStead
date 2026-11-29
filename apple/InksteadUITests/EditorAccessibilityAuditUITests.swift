// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The system accessibility audit on the editor's parts, one by one, in light, in dark and at the
/// largest text size (UI-22, design/accessibility.md): the bars and the tools (the iPad's tray, the
/// phone's fan), the pen box, More, More tools, the shape panel, the selection bar, the page overview
/// and its page menu, the paper sheet, Notebook settings and the live math card.
///
/// Each part gets a launch of its own, so no part depends on closing the one before. All issues are
/// collected and listed in one failure, the part's name first. AccessibilityUITests audits the
/// library, the plain editor, Settings, a Markdown note and the lock screen.
final class EditorAccessibilityAuditUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testTheEditorsPartsInLight() {
        audit(Look(name: "light", arguments: ["-ui.theme", "light"], types: AccessibilityAudit.defaultSize))
    }

    @MainActor
    func testTheEditorsPartsInDark() {
        audit(Look(name: "dark", arguments: ["-ui.theme", "dark"], types: AccessibilityAudit.defaultSize))
    }

    @MainActor
    func testTheEditorsPartsAtTheLargestTextSize() {
        audit(Look(
            name: "largest text",
            arguments: ["-ui.theme", "light", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"],
            types: AccessibilityAudit.textSize
        ))
    }

    /// HIG: every button is a hit area of at least 44 by 44 pt. The pen box's Close and Delete and the
    /// shape panel's fills were 36, the title bar's Text, Shapes and Image 38.
    @MainActor
    func testTheSmallButtonsOfTheEditorAreAtLeast44Points() {
        var small: [String] = []
        func check(_ element: XCUIElement, _ name: String) {
            guard element.exists else { return small.append("\(name) not found") }
            let frame = element.frame
            if frame.width < 44 - 0.01 || frame.height < 44 - 0.01 { small.append("\(name): \(frame.size)") }
        }
        for part in parts where ["editor", "pen box", "shape panel"].contains(part.name) {
            let app = XCUIApplication()
            XCUIDevice.shared.orientation = .portrait
            app.launchArguments += ["-pen.fingerDrawing", "always"]
            app.launchArguments += UITestLaunch.fresh()
            UITestLaunch.silenceLogs(app)
            app.launch()
            guard let canvas = openNotebook(app, titled: nil), part.open(app, canvas) else {
                small.append("\(part.name) not reached")
                continue
            }
            switch part.name {
            case "editor":
                // Beside the title only where the title bar is wide enough.
                for id in ["editor.insert.text", "editor.insert.shapes", "editor.insert.image"] where app.buttons[id].firstMatch.exists {
                    check(app.buttons[id].firstMatch, id)
                }
            case "pen box":
                // Close in the iPad's popover and panel (penBox.close); the iPhone's sheet ends with Done (penBox.done),
                // a text button of the design system, and has no Close.
                let close = app.buttons["penBox.close"].firstMatch
                if close.exists || isPad { check(close, "pen box Close") }
                if app.buttons["penBox.delete"].firstMatch.exists { check(app.buttons["penBox.delete"].firstMatch, "penBox.delete") }
            default:
                check(app.buttons["No fill"].firstMatch, "shape panel No fill")
            }
        }
        XCTAssertTrue(small.isEmpty, "buttons under 44 pt:\n" + small.joined(separator: "\n"))
    }

    // MARK: The walk

    private struct Look {
        let name: String
        let arguments: [String]
        let types: XCUIAccessibilityAuditType
    }

    private struct Part {
        let name: String
        /// The notebook to open: the sample, or the first whose title contains this.
        var notebook: String?
        var arguments: [String] = []
        /// Opens the part on the editor; false when it did not come.
        let open: @MainActor (XCUIApplication, XCUIElement) -> Bool
    }

    @MainActor private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    @MainActor private var parts: [Part] {
        let pad = isPad
        return [
            Part(name: "editor") { app, _ in
                app.buttons["tool.penBox"].firstMatch.waitForExistence(timeout: 10)
            },
            Part(name: pad ? "tool tray" : "tool fan") { app, _ in
                if pad { return app.descendants(matching: .any)["toolTray"].firstMatch.waitForExistence(timeout: 10) }
                return Self.tap(app.buttons["tool.fan"].firstMatch, shows: app.buttons["tool.highlighter"].firstMatch)
            },
            Part(name: "pen box") { app, _ in
                Self.tap(app.buttons["tool.penBox"].firstMatch, shows: app.descendants(matching: .any)["penBox"].firstMatch)
            },
            Part(name: "More") { app, _ in
                Self.tap(app.descendants(matching: .any)["editor.more"].firstMatch, shows: app.buttons["editor.find"].firstMatch)
            },
            Part(name: "More tools") { app, _ in
                Self.openMoreTools(app)
            },
            Part(name: "shape panel") { app, _ in
                let rectangle = app.buttons["shape.rectangle"].firstMatch
                let onBar = app.buttons["tool.shape"].firstMatch
                if !onBar.exists {
                    guard Self.openMoreTools(app) else { return false }
                }
                let shape = onBar.exists ? onBar : MoreToolsPanel.tile(app, "tool.shape")
                guard shape.waitForExistence(timeout: 5) else { return false }
                shape.tap()
                if !rectangle.waitForExistence(timeout: 3) { app.buttons["tool.shapePanel"].firstMatch.tap() }
                return rectangle.waitForExistence(timeout: 5)
            },
            Part(name: "selection bar") { app, canvas in
                // A stroke on empty paper, then a lasso tap on it.
                let (from, to) = pad
                    ? (CGVector(dx: 0.3, dy: 0.75), CGVector(dx: 0.6, dy: 0.76))
                    : (CGVector(dx: 0.2, dy: 0.62), CGVector(dx: 0.7, dy: 0.62))
                canvas.coordinate(withNormalizedOffset: from).press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: to))
                if !pad { app.buttons["tool.fan"].firstMatch.tap() }
                let lasso = app.buttons["tool.lasso"].firstMatch
                guard lasso.waitForExistence(timeout: 5) else { return false }
                lasso.tap()
                canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: (from.dy + to.dy) / 2)).tap()
                return app.buttons["selection.more"].firstMatch.waitForExistence(timeout: 5)
            },
            Part(name: "page overview") { app, _ in
                Self.moreRow(app, "editor.overview", shows: app.descendants(matching: .any)["overview.page.1"].firstMatch)
            },
            Part(name: "page menu") { app, _ in
                let page = app.descendants(matching: .any)["overview.page.1"].firstMatch
                guard Self.moreRow(app, "editor.overview", shows: page) else { return false }
                page.press(forDuration: 1.0)
                return app.buttons["pageMenu.duplicate"].firstMatch.waitForExistence(timeout: 5)
            },
            Part(name: "paper sheet") { app, _ in
                Self.moreRow(app, "editor.changePaper", shows: app.buttons["template.confirm"].firstMatch)
            },
            Part(name: "Notebook settings") { app, _ in
                Self.moreRow(app, "editor.more.settings", shows: app.buttons["notebookSettings.close"].firstMatch)
            },
            Part(name: "live math card", notebook: "Live math", arguments: ["-demo.liveMath"]) { app, _ in
                // The page is read when it opens; a simulator that reads no math has no answer to tap.
                let answer = app.descendants(matching: .any).matching(identifier: "livemath.answer").firstMatch
                guard answer.waitForExistence(timeout: 60) else { return false }
                return Self.tap(answer, shows: app.descendants(matching: .any)["livemath.card"].firstMatch)
            },
        ]
    }

    @MainActor
    private func audit(_ look: Look) {
        var issues: [String] = []
        var notReached: [String] = []
        for part in parts {
            let app = XCUIApplication()
            // Portrait: the stroke of the selection bar lands on empty paper of the sample's first page.
            XCUIDevice.shared.orientation = .portrait
            app.launchArguments += ["-pen.fingerDrawing", "always"] + look.arguments + part.arguments
            app.launchArguments += UITestLaunch.fresh()
            UITestLaunch.silenceLogs(app)
            app.launch()
            guard let canvas = openNotebook(app, titled: part.notebook) else {
                notReached.append("\(part.name): the notebook did not open")
                continue
            }
            guard part.open(app, canvas) else {
                notReached.append(part.name)
                continue
            }
            // Text still fading in reads as low contrast.
            Thread.sleep(forTimeInterval: 1)
            // The notebook's title in the title bar doesn't grow and ends in "…" (design/accessibility.md).
            let title = app.staticTexts["editor.title"].firstMatch
            let allowed: Set<String> = title.exists ? [title.label] : []
            // barsCapText: a sheet's navigation bar (More's and the shape panel's Done) stops its text growing by design,
            // as AccessibilityUITests allows for every screen (HIG: Toolbars).
            issues += AccessibilityAudit.run(app, "\(look.name), \(part.name)", types: look.types, allowedTruncation: allowed,
                                             describingElementsOffScreen: false, barsCapText: true)
        }
        if !notReached.isEmpty {
            print("[\(look.name)] parts not reached: \(notReached.joined(separator: "; "))")
        }
        let attachment = XCTAttachment(string: (issues + notReached.map { "not reached: \($0)" }).joined(separator: "\n"))
        attachment.name = "accessibility audit, \(look.name)"
        attachment.lifetime = .keepAlways
        add(attachment)
        // The live math card needs a simulator that reads handwriting; every other part must be reached.
        let missing = notReached.filter { $0 != "live math card" }
        XCTAssertTrue(missing.isEmpty, "parts not reached (\(look.name)): \(missing.joined(separator: "; "))")
        XCTAssertTrue(issues.isEmpty, "accessibility audit (\(look.name)), \(issues.count) issues:\n" + issues.joined(separator: "\n"))
    }

    // MARK: Helpers

    /// The canvas of the sample notebook, or of the first whose title contains `titled`.
    @MainActor
    private func openNotebook(_ app: XCUIApplication, titled: String?) -> XCUIElement? {
        if !isPad {
            let canvas = PhoneLibrary.openNotebook(app, titled: titled)
            return canvas.exists ? canvas : nil
        }
        var notebooks = app.buttons.matching(identifier: "library.notebook")
        if let titled { notebooks = notebooks.matching(NSPredicate(format: "label CONTAINS %@", titled)) }
        let notebook = notebooks.firstMatch
        guard notebook.waitForExistence(timeout: 20) else { return nil }
        let canvas = app.otherElements["editor.canvas"].firstMatch
        return Self.tap(notebook, shows: canvas, wait: 15) ? canvas : nil
    }

    /// Taps `element` until `next` shows, up to three times (a tap sent while a screen still moves is dropped).
    @MainActor
    private static func tap(_ element: XCUIElement, shows next: XCUIElement, wait: TimeInterval = 5) -> Bool {
        for _ in 0..<3 {
            if next.exists { return true }
            if element.waitForExistence(timeout: 10), element.isHittable { element.tap() }
            if next.waitForExistence(timeout: wait) { return true }
        }
        return next.exists
    }

    @MainActor
    private static func openMoreTools(_ app: XCUIApplication) -> Bool {
        let button = app.buttons["tool.more"].firstMatch.exists ? app.buttons["tool.more"].firstMatch : app.buttons["tool.moreTools"].firstMatch
        return tap(button, shows: app.descendants(matching: .any)["moreTools.panel"].firstMatch)
    }

    /// Opens More and taps its row `id`, until `next` shows.
    @MainActor
    private static func moreRow(_ app: XCUIApplication, _ id: String, shows next: XCUIElement) -> Bool {
        let row = app.buttons[id].firstMatch
        guard tap(app.descendants(matching: .any)["editor.more"].firstMatch, shows: row) else { return false }
        row.tap()
        return next.waitForExistence(timeout: 5)
    }
}
