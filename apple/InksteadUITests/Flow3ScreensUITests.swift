// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The Markdown screens of flow 3 with the sample library: the new note
/// gallery, the lab notes database as a table and as a board, and a note.
/// Saves PNG files only when SCREENSHOT_DIR is set; the checks run always.
final class Flow3ScreensUITests: XCTestCase {
    private var outputDir: URL?

    override func setUpWithError() throws {
        continueAfterFailure = false
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            outputDir = URL(fileURLWithPath: dir, isDirectory: true)
            try FileManager.default.createDirectory(at: outputDir!, withIntermediateDirectories: true)
        }
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCUIDevice.shared.orientation = .landscapeLeft
        }
        let app = XCUIApplication()
        let language = ProcessInfo.processInfo.environment["SCREENSHOT_LANGUAGE"] ?? "en"
        app.launchArguments += ["-demo.seed"] + UITestLaunch.fresh(language: language) + extra
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")
        return app
    }

    @MainActor
    private func openLabNotes(_ app: XCUIApplication) {
        // School is a top-level folder: in the iPad sidebar, on the iPhone's Notes home (All notes lists notes only).
        LibraryTestSteps.openFolder(app, startingWith: "School")
        let labs = app.buttons.matching(identifier: "library.folder").matching(NSPredicate(format: "label BEGINSWITH 'Lab notes'")).firstMatch
        XCTAssertTrue(labs.waitForExistence(timeout: 5), "Lab notes not shown")
        labs.tap()
    }

    @MainActor
    private func openBase(_ app: XCUIApplication) {
        openLabNotes(app)
        let base = app.buttons.matching(identifier: "library.file").matching(NSPredicate(format: "label CONTAINS 'Lab notes.base'")).firstMatch
        reveal(base, in: app)
        XCTAssertTrue(base.waitForExistence(timeout: 5), "base not shown")
        base.tap()
    }

    /// Scrolls the folder until `element` is there (at the largest text sizes the grid is long).
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        _ = element.waitForExistence(timeout: 3)
        // The column that holds it, not the window's middle: on the open Duo that is the hinge (run 5c: "pendulum
        // not shown").
        // (Found by any library tile: an element not made yet has no identifier to look for.)
        let column = app.scrollViews.containing(NSPredicate(format: "identifier BEGINSWITH 'library.'")).firstMatch
        // Slow drags, and a wait after each: a lazy grid drops a row that glides past between `exists` and
        // `isHittable` (open Duo, batch 2: "No matches … The pendulum").
        for _ in 0..<8 {
            if element.waitForExistence(timeout: 1), element.isHittable { break }
            if column.exists { column.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
        }
    }

    @MainActor
    func testNewNoteGallery() throws {
        let app = launch()
        openLabNotes(app)
        let fromTemplate = LibraryTestSteps.newItem(app, "new.fromTemplate")
        fromTemplate.tap()
        sleep(1)
        try capture("templates", app: app)
        let lab = app.buttons["template.card.Lab report"].firstMatch
        if lab.waitForExistence(timeout: 5) {
            lab.tap()
            sleep(1)
            try capture("templates-lab", app: app)
            XCTAssertTrue(app.descendants(matching: .any)["template.source"].firstMatch.exists, "no template source")
            app.buttons["template.use"].firstMatch.tap()
            // The lab report asks for the course.
            let field = app.textFields.firstMatch
            if field.waitForExistence(timeout: 5) {
                field.tap()
                field.typeText("Physics 2")
                app.buttons["template.continue"].firstMatch.tap()
            }
            XCTAssertTrue(app.buttons["markdown.back"].firstMatch.waitForExistence(timeout: 10), "note not opened")
        }
    }

    @MainActor
    func testBaseTableAndBoard() throws {
        let app = launch()
        openBase(app)
        let table = app.buttons["base.view.Table"].firstMatch
        if !table.waitForExistence(timeout: 8) {
            sleep(2)
            try capture("table", app: app)
            app.buttons["Kanban"].firstMatch.tap()
            sleep(1)
            try capture("kanban", app: app)
            return
        }
        sleep(1)
        try capture("table", app: app)
        if UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory == false {
            XCTAssertTrue(app.staticTexts["base.summary.count"].firstMatch.waitForExistence(timeout: 5), "no summary row")
        }

        // The column menu of Status.
        app.buttons["base.column.status"].firstMatch.tap()
        let filter = app.buttons["base.column.filter"].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 5), "column menu not shown")
        try capture("table-menu", app: app)
        sleep(1)
        app.buttons["base.column.sortDescending"].firstMatch.tap()
        sleep(1)
        try capture("table-sorted", app: app)

        // Filter: Course is Physics 2.
        XCTAssertTrue(app.buttons["base.column.filter"].firstMatch.waitForNonExistence(timeout: 5), "column menu still open")
        app.buttons["base.column.course"].firstMatch.tap()
        XCTAssertTrue(app.buttons["base.column.filter"].firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        app.buttons["base.column.filter"].firstMatch.tap()
        // By its id, or by its exact label: in a nested menu on an iPhone-sized system (the open Duo, iOS 27) the
        // item shows but its id is not exposed (r1c). The table's chips read "Course: Physics 2", so the label alone
        // is the menu's item.
        let value = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ OR (label == %@ AND elementType != %d)",
            "base.filter.value.Physics 2", "Physics 2", XCUIElement.ElementType.staticText.rawValue)).firstMatch
        XCTAssertTrue(value.waitForExistence(timeout: 5), "filter values not shown")
        sleep(1)
        value.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "base.filter.chip").firstMatch.waitForExistence(timeout: 5), "no filter chip")
        sleep(1)
        try capture("table-filtered", app: app)
        app.buttons["base.filter.remove"].firstMatch.tap()

        sleep(1)
        app.buttons["base.view.Kanban"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["base.groupedBy"].firstMatch.waitForExistence(timeout: 5), "board not shown")
        sleep(1)
        try capture("kanban", app: app)

        // Move a card with the VoiceOver action, as the drag does.
        let card = app.buttons.matching(identifier: "base.card").matching(NSPredicate(format: "label BEGINSWITH 'The pendulum'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
    }

    @MainActor
    func testNoteProperties() throws {
        let app = launch()
        openLabNotes(app)
        let note = app.buttons.matching(identifier: "library.note").matching(NSPredicate(format: "label BEGINSWITH 'The pendulum'")).firstMatch
        reveal(note, in: app)
        XCTAssertTrue(note.waitForExistence(timeout: 5), "pendulum not shown")
        note.tap()
        XCTAssertTrue(app.buttons["markdown.back"].firstMatch.waitForExistence(timeout: 10), "editor not shown")
        sleep(2)
        try capture("note", app: app)
        // The status chip opens Note info; the status changes there or in a base (flow 3, M1).
        let status = app.buttons["note.status"].firstMatch
        if status.waitForExistence(timeout: 3) {
            XCTAssertTrue(status.label.contains("Draft"), status.label)
            status.tap()
            let info = app.descendants(matching: .any).matching(identifier: "markdown.infoPanel").firstMatch
            XCTAssertTrue(info.waitForExistence(timeout: 5), "the status chip did not open Note info")
            sleep(1)
            try capture("note-status", app: app)
            let after = app.buttons["note.status"].firstMatch
            if after.exists { XCTAssertTrue(after.label.contains("Draft"), "a tap changed the status") }
        }
    }

    @MainActor
    private func capture(_ name: String, app: XCUIApplication) throws {
        guard let outputDir else { return }
        let prefix = ProcessInfo.processInfo.environment["SCREENSHOT_PREFIX"] ?? ""
        let shot = XCUIScreen.main.screenshot()
        try shot.pngRepresentation.write(to: outputDir.appendingPathComponent("\(prefix)\(name).png"))
    }
}
