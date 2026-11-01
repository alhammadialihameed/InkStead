// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Runs the system accessibility audit on the main screens: the library,
/// the notebook editor, a Markdown note, the graph, Settings and the lock
/// screen. At the default text size it checks labels, traits, hit regions
/// and element detection; the text size checks run at the largest size.
/// Contrast (UI-22) is not part of this pass yet. design/accessibility.md
/// has the rules these checks stand for.
final class AccessibilityUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated {
            XCUIDevice.shared.orientation = .portrait
        }
        super.tearDown()
    }

    @MainActor
    func testLibraryEditorAndSettings() throws {
        let app = launch()
        var issues: [String] = []

        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        audit(app, "library", into: &issues)

        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "canvas not shown")
        // The page tells VoiceOver where it is, not just "Page".
        XCTAssertTrue(canvas.label.contains("1"), "the page has no number: \(canvas.label)")
        audit(app, "notebook editor", into: &issues)

        app.buttons["editor.back"].firstMatch.tap()
        let settings = app.buttons["settings.open"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10), "settings button not found")
        settings.tap()
        XCTAssertTrue(app.buttons["settings.about"].firstMatch.waitForExistence(timeout: 5) || app.buttons["settings.theme"].firstMatch.exists)
        audit(app, "settings", into: &issues)

        XCTAssertTrue(issues.isEmpty, "accessibility audit:\n" + issues.joined(separator: "\n"))
    }

    @MainActor
    func testMarkdownNoteAndGraph() throws {
        let app = launch()
        var issues: [String] = []

        let new = app.descendants(matching: .any).matching(identifier: "library.new").firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 10), "New menu not found")
        new.tap()
        app.buttons["new.note"].firstMatch.tap()
        let title = app.descendants(matching: .any).matching(identifier: "markdown.title").firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10), "Markdown editor not shown")
        audit(app, "markdown editor", into: &issues)

        let graph = app.descendants(matching: .any).matching(identifier: "markdown.graph").firstMatch
        if graph.waitForExistence(timeout: 3) {
            graph.tap()
            XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "graph.panel").firstMatch.waitForExistence(timeout: 5))
            audit(app, "graph", into: &issues)
        }

        XCTAssertTrue(issues.isEmpty, "accessibility audit:\n" + issues.joined(separator: "\n"))
    }

    @MainActor
    func testLockScreen() throws {
        // App lock on, and no passcode on the simulator: the lock screen stays.
        // Quoted: a launch argument is read as a property list, and the setting is a JSON string.
        let app = launch(["-privacy.appLock", #""{\"after\":0,\"on\":true,\"quickCapture\":false}""#])
        let unlock = app.buttons["applock.unlock"].firstMatch
        XCTAssertTrue(unlock.waitForExistence(timeout: 10), "lock screen not shown")
        // The checks the audit makes, by hand: the lock window sits above the
        // app, where the audit sometimes can't reach it.
        XCTAssertFalse(unlock.label.isEmpty, "Unlock has no label")
        XCTAssertGreaterThanOrEqual(unlock.frame.height, 44)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label != ''")).count >= 2, "title or message missing")
        XCTAssertFalse(app.images["applock.screen"].exists, "the lock symbol should be hidden")
        var issues: [String] = []
        app.activate()
        audit(app, "lock screen", into: &issues)
        // "Invalid target app": the audit can't reach the lock window.
        issues.removeAll { $0.contains("Invalid target app") }
        XCTAssertTrue(issues.isEmpty, "accessibility audit:\n" + issues.joined(separator: "\n"))
    }

    @MainActor
    func testLargestTextSize() throws {
        // The largest accessibility size: nothing important may be cut off.
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10))
        var issues: [String] = []
        // The search field's placeholder wraps to two lines and shows whole
        // (checked on screen); the audit still calls it clipped.
        Self.allowedTruncation = [app.buttons["sidebar.search"].firstMatch.staticTexts.firstMatch.label]
        audit(app, "library at the largest text size", types: [.dynamicType, .textClipped], into: &issues)
        notebook.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 10))
        Self.allowedTruncation = [app.staticTexts["editor.title"].firstMatch.label]
        defer { Self.allowedTruncation = [] }
        audit(app, "notebook editor at the largest text size", types: [.dynamicType, .textClipped], into: &issues)
        XCTAssertTrue(issues.isEmpty, "accessibility audit:\n" + issues.joined(separator: "\n"))
    }

    // MARK: Helpers

    @MainActor
    private func launch(_ arguments: [String] = []) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCUIDevice.shared.orientation = .landscapeLeft
        }
        let app = XCUIApplication()
        app.launchArguments += arguments
        app.launch()
        if UIDevice.current.userInterfaceIdiom != .pad {
            app.tabBars.buttons["Notes"].tap()
            app.buttons["notes.allNotes"].firstMatch.tap()
        }
        return app
    }

    /// Collects every issue instead of stopping at the first, so one run
    /// shows the whole list.
    @MainActor
    private func audit(
        _ app: XCUIApplication, _ screen: String,
        types: XCUIAccessibilityAuditType = AccessibilityUITests.defaultSize, into issues: inout [String]
    ) {
        var found: [String] = []
        do {
            try app.performAccessibilityAudit(for: types) { issue in
                // Read the element once: a second read can come back empty.
                let element = issue.element.map { (type: $0.elementType, id: $0.identifier, label: $0.label) }
                if Self.ignored(issue.auditType, element) { return true }
                let what = element.map { "\($0.type.rawValue) '\($0.id)' '\($0.label)'" } ?? "-"
                found.append("[\(screen)] \(issue.auditType): \(issue.compactDescription) — \(what)")
                return true
            }
        } catch {
            found.append("[\(screen)] audit failed: \(error)")
        }
        issues += found
    }

    /// Everything but contrast and the text size checks, which belong to the
    /// largest size.
    private static let defaultSize: XCUIAccessibilityAuditType =
        XCUIAccessibilityAuditType.all.subtracting([.contrast, .dynamicType, .textClipped])

    /// System parts the app doesn't own (the status bar, the keyboard), and
    /// what design/accessibility.md allows: titles in bars that don't grow
    /// end in "…" (VoiceOver reads them whole), and the wordmark in the
    /// navigation bar stops growing at the first accessibility size.
    /// Titles of bars that don't grow, read from the screen before the audit.
    private static var allowedTruncation: Set<String> = []

    private static func ignored(
        _ type: XCUIAccessibilityAuditType, _ element: (type: XCUIElement.ElementType, id: String, label: String)?
    ) -> Bool {
        guard let element else { return false }
        if type == .textClipped, allowedTruncation.contains(element.label) { return true }
        if type == .dynamicType, element.label == "Inkstead" { return true }
        return element.id.hasPrefix("UIStatusBar") || element.type == .key || element.type == .keyboard
    }
}
