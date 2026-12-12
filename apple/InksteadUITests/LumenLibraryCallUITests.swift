// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

@MainActor
final class LumenLibraryCallUITests: XCTestCase {
    private let app = XCUIApplication()
    private let env = ProcessInfo.processInfo.environment
    private var language: String { env["SCREENSHOT_LANGUAGE"] ?? "en" }
    private var theme: String { env["SCREENSHOT_THEME"] ?? "light" }
    private var any: XCUIElementQuery { app.descendants(matching: .any) }

    private func launch(tablet: String, phone: String, extra: [String] = []) {
        continueAfterFailure = false
        app.launchArguments += UITestLaunch.fresh(language: language) + ["-demo.seed", "-lumen.all", "-ui.theme", theme] + extra
        UITestLaunch.silenceLogs(app)
        app.launch()
        let wide = PhoneLibrary.usesTabletShell(app)
        if wide {
            LibraryTestSteps.showSidebar(app)
            SidebarList.row(app, tablet).tap()
        } else {
            PhoneLibrary.showNotes(app)
            // Daily notes adds a folder above Knowledge. The list creates rows as they scroll into view.
            let place = any[phone].firstMatch
            for _ in 0..<4 where !place.waitForExistence(timeout: 1) || !place.isHittable {
                app.swipeUp(velocity: .slow)
            }
            element(phone).tap()
        }
    }

    private func element(_ id: String) -> XCUIElement {
        let match = any[id].firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 15), id)
        return match
    }

    private func capture(_ name: String) throws {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = env["SCREENSHOT_DIR"], !dir.isEmpty {
            let folder = URL(fileURLWithPath: dir, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let device = PhoneLibrary.usesTabletShell(app) ? "ipad" : "iphone"
            try shot.pngRepresentation.write(to: folder.appendingPathComponent("\(device)-\(theme)-\(language)-\(name).png"))
        }
    }

    func testTagRemovalShot() throws {
        launch(tablet: "sidebar.tags", phone: "notes.tags", extra: ["-lumen.extraPlaces"])
        element("tags.tag").press(forDuration: 1)
        element("tags.removeEverywhere").tap()
        element("tags.includeNested").tap()
        _ = element("tags.preview")
        try capture("tag-removal")
        let confirm = element("tags.confirmRemoval")
        XCTAssertTrue(confirm.isEnabled)
        confirm.tap()
        _ = element("tags.outcome")
    }

    func testDatabaseViewsShot() throws {
        launch(tablet: "sidebar.knowledge.hub", phone: "notes.knowledge")
        if PhoneLibrary.usesTabletShell(app) {
            _ = element("knowledge.tabs")
            app.buttons[language == "ar" ? "قواعد البيانات" : "Databases"].firstMatch.tap()
        }
        _ = element("knowledge.base")
        // The row reads the view name and its source file together.
        let board = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@",
                                                     "knowledge.base", "Kanban, School/Lab notes/Lab notes.base")).firstMatch
        XCTAssertTrue(board.waitForExistence(timeout: 10))
        if !board.isHittable { app.swipeUp() }
        try capture("database-views")
        board.tap()
        _ = element("base.back")
    }

    func testDayPreviewShot() throws {
        launch(tablet: "sidebar.knowledge.hub", phone: "notes.knowledge", extra: ["-demo.dayPreview"])
        if PhoneLibrary.usesTabletShell(app) {
            _ = element("knowledge.tabs")
            let title = ["nl": "Dagnotities", "ar": "الملاحظات اليومية"][language] ?? "Daily notes"
            app.buttons[title].firstMatch.tap()
        } else {
            element("knowledge.go.daily").tap()
        }
        let existing = element("knowledge.day.note")
        if !existing.isHittable { app.swipeUp() }
        existing.tap()
        let preview = element("knowledge.excerpt")
        if !preview.isHittable { app.swipeUp() }
        XCTAssertFalse(preview.label.isEmpty)
        try capture("day-preview")
        let day = element("knowledge.day")
        if !day.isHittable { app.swipeDown() }
        day.tap()
        let create = element("knowledge.openDay")
        if !create.isHittable { app.swipeUp() }
        XCTAssertTrue(element("knowledge.calendar").descendants(matching: .any)["knowledge.counts"].exists)
        XCTAssertTrue(preview.waitForNonExistence(timeout: 5))
        create.tap()
        _ = element("markdown.title")
    }

    func testReadingPositionShot() throws {
        continueAfterFailure = false
        app.launchArguments += UITestLaunch.fresh(language: language) + ["-demo.seed", "-lumen.all", "-ui.theme", theme]
        UITestLaunch.silenceLogs(app)
        app.launch()
        let wide = PhoneLibrary.usesTabletShell(app)
        // The last tile in the unfiltered grid can sit under the floating search field.
        if !wide {
            PhoneLibrary.showNotes(app)
            element("notes.allNotes").tap()
        }
        element("library.kind.notebooks").tap()
        let notebook = app.buttons.matching(identifier: "library.notebook")
            .matching(NSPredicate(format: "label CONTAINS %@", "Sketchbook")).firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10))
        notebook.tap()
        _ = element("editor.canvas")
        element("editor.back").tap()
        if wide { LibraryTestSteps.showSidebar(app) } else { PhoneLibrary.showNotes(app) }
        element(wide ? "sidebar.recent" : "notes.recent").tap()
        let row = element("recent.item")
        let page = ["nl": "Pagina", "ar": "الصفحة"][language] ?? "Page"
        let loaded = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", page), object: row)
        XCTAssertEqual(XCTWaiter.wait(for: [loaded], timeout: 10), .completed)
        XCTAssertEqual(row.elementType, .button)
        XCTAssertTrue(row.label.contains("Sketchbook"))
        // XCTest also exposes the drawing's text descendants. Check the actionable
        // element and its combined label, including the position exactly once.
        XCTAssertEqual(row.label.components(separatedBy: page).count, 2)
        XCTAssertEqual(app.buttons.matching(NSPredicate(
            format: "label CONTAINS %@ AND label CONTAINS %@", "Sketchbook", page
        )).count, 1)
        try capture("reading-position")
    }
}
