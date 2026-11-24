// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Runs the system accessibility audit on the main screens: the library,
/// the notebook editor, a Markdown note, the graph, Settings and the lock
/// screen. At the default text size it checks labels, traits, hit regions,
/// element detection and contrast (UI-22); the text size checks run at the
/// largest size. design/accessibility.md has the rules these checks stand for.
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
        // Text still fading in reads as low contrast.
        Thread.sleep(forTimeInterval: 1)
        audit(app, "library", into: &issues)

        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "canvas not shown")
        // The page tells VoiceOver where it is, not just "Page".
        XCTAssertTrue(canvas.label.contains("1"), "the page has no number: \(canvas.label)")
        // Each text box on the page is read with its text (AccessibilityTests
        // checks how). The audit can't reach the boxes below the visible part
        // of the page and calls them elements without a description.
        let boxes = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Text box: '"))
        XCTAssertGreaterThan(boxes.count, 0, "the sample's text boxes are not read")
        audit(app, "notebook editor", describingElementsOffScreen: false, into: &issues)

        app.buttons["editor.back"].firstMatch.tap()
        let settings = app.buttons["settings.open"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10), "settings button not found")
        settings.tap()
        XCTAssertTrue(app.buttons["settings.about"].firstMatch.waitForExistence(timeout: 5) || app.buttons["settings.theme"].firstMatch.exists)
        // The library shows beside the settings sheet but is out of reach
        // while the sheet is up; the audit reads its text as text without an
        // element, with no element to point at.
        audit(app, "settings", detectingTextOutsideElements: false, into: &issues)

        XCTAssertTrue(issues.isEmpty, "accessibility audit:\n" + issues.joined(separator: "\n"))
    }

    @MainActor
    func testMarkdownNoteAndGraph() throws {
        let app = launch()
        var issues: [String] = []

        // The new library is ready once the sample shows.
        XCTAssertTrue(app.buttons["library.notebook"].firstMatch.waitForExistence(timeout: 10), "no notebook in All notes")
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
        // Let the first screen settle before the text is measured.
        Thread.sleep(forTimeInterval: 1)
        var issues: [String] = []
        // The search field's placeholder wraps to two lines and shows whole
        // (checked on screen); the audit still calls it clipped.
        // So does the sample's title in its Recent card, on two lines.
        Self.allowedTruncation = [app.buttons["sidebar.search"].firstMatch.staticTexts.firstMatch.label, "Welcome to Inkstead"]
        audit(app, "library at the largest text size", types: [.dynamicType, .textClipped], into: &issues)
        // On screen, but the tall tile can still read as not hittable.
        notebook.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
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
        // UI-15: past the first run, in a new library with only the sample:
        // no notes or open tabs an earlier test left behind.
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        if UIDevice.current.userInterfaceIdiom != .pad {
            app.tabBars.buttons["Notes"].tap()
            app.buttons["notes.allNotes"].firstMatch.tap()
        }
        return app
    }

    @MainActor
    private func audit(
        _ app: XCUIApplication, _ screen: String,
        types: XCUIAccessibilityAuditType = AccessibilityAudit.defaultSize,
        detectingTextOutsideElements: Bool = true, describingElementsOffScreen: Bool = true, into issues: inout [String]
    ) {
        issues += AccessibilityAudit.run(
            app, screen, types: types, allowedTruncation: Self.allowedTruncation,
            detectingTextOutsideElements: detectingTextOutsideElements, describingElementsOffScreen: describingElementsOffScreen
        )
    }

    /// Titles of bars that don't grow, read from the screen before the audit.
    private static var allowedTruncation: Set<String> = []
}
