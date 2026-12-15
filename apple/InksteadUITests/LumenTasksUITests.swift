// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The Lumen Tasks place (`-lumen.tasks`, Debug builds) with the sample: the quick add puts a task for today in the
/// list with its date chip, and its round checkbox ticks it.
final class LumenTasksUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testAddAndCheckMarkdownStep() {
        let app = LumenTasks.open()
        LumenTasks.addStep(app, text: "Check units")
        let edit = app.descendants(matching: .any)["tasks.step.edit"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        XCTAssertEqual(edit.label, "Edit step Check units")
        let step = app.buttons["tasks.step.toggle"].firstMatch
        step.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'tasks.step.toggle' AND value == 'Done'"))
            .firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheQuickAddListsATaskForTodayAndItsCheckboxTicksIt() throws {
        let app = LumenTasks.open()
        let field = app.textFields["tasks.quickAdd.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "no quick add")
        field.tap()
        field.typeText("Water the basil")
        app.buttons["tasks.quickAdd.add"].firstMatch.tap()
        let row = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "tasks.row", "Water the basil")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the added task is not listed")
        XCTAssertEqual(row.value as? String, "Not done")
        let left = field.value as? String ?? ""
        XCTAssertTrue(left.isEmpty || left == field.placeholderValue, "the field was not emptied: \(left)")

        XCTAssertTrue(app.buttons["tasks.row.date"].firstMatch.exists, "no date chip")

        // The checkbox is the row's leading 44 points. A done task leaves the open list (Show done is off).
        row.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 26, dy: row.frame.height / 2)).tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "the checkbox did not tick the task")
        // Show done brings it back, ticked.
        app.buttons["Show done"].firstMatch.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the done task is not listed with Show done")
        XCTAssertEqual(row.value as? String, "Done")
    }

    /// A sample task in No date still opens the task's panel and its date and reminder picker from the Lumen row.
    @MainActor
    func testAnUndatedTaskShowsAddDateAndOpensItsPanel() throws {
        let app = LumenTasks.open()
        LumenTasks.unfoldNoDate(app)
        let row = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "tasks.row", "Measure each length three times")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "sample task not listed")
        row.tap()
        let date = app.buttons["tasks.panel.date"].firstMatch
        XCTAssertTrue(date.waitForExistence(timeout: 5), "panel not shown")
        date.tap()
        XCTAssertTrue(app.staticTexts["tasks.picker.line"].firstMatch.waitForExistence(timeout: 5), "the picker did not open")
    }

    /// Review 3: on an iPhone the sort order is in a menu (the words beside the filters cut the second filter off),
    /// and its value says which order is on.
    @MainActor
    func testOnAnIPhoneTheSortOrderIsAMenu() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "the iPad keeps the words beside the filters")
        let app = LumenTasks.open()
        let sort = app.buttons["tasks.sort"].firstMatch
        XCTAssertTrue(sort.waitForExistence(timeout: 5), "no sort menu")
        XCTAssertEqual(sort.value as? String, "Sorted by date")
        // The third filter is whole beside the sort menu (it was cut to half its icon).
        let tag = app.buttons["tasks.filter.tag"].firstMatch
        XCTAssertTrue(tag.exists, "no Tag filter")
        XCTAssertLessThanOrEqual(tag.frame.maxX, sort.frame.minX, "the Tag filter \(tag.frame) runs under the sort menu \(sort.frame)")
        sort.tap()
        let priority = app.buttons["tasks.sort.priority"].firstMatch
        XCTAssertTrue(priority.waitForExistence(timeout: 5), "the menu did not open")
        priority.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == %@ AND value == %@", "tasks.sort", "Sorted by priority"))
            .firstMatch.waitForExistence(timeout: 5), "the order did not change")
    }
}

enum LumenTasks {
    @MainActor
    static func addStep(_ app: XCUIApplication, text: String) {
        unfoldNoDate(app)
        let row = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == 'tasks.row' AND label CONTAINS 'Measure each length three times'"
        )).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let field = app.textFields["tasks.step.name"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(text)
        let save = app.buttons["tasks.step.save"].firstMatch
        if !save.isHittable { field.swipeUp() }
        save.tap()
        XCTAssertTrue(app.buttons["tasks.step.toggle"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    static func open(language: String = "en", extra: [String] = [], landscape: Bool = true, landing: Bool = false) -> XCUIApplication {
        // The iPad in landscape, its sidebar beside the content (as TasksUITests); the iPhone has the Tasks tab.
        if landscape, UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed", "-lumen.tasks"] + extra + UITestLaunch.fresh(language: language)
        UITestLaunch.silenceLogs(app)
        app.launch()
        if PhoneLibrary.usesTabletShell(app) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 10), "app did not start")
        let tasks = PhoneLibrary.usesTabletShell(app) ? SidebarList.row(app, "sidebar.tasks") : PhoneTabs.tab(app, "Tasks")
        XCTAssertTrue(tasks.waitForExistence(timeout: 5), "Tasks not in the sidebar or the tab bar")
        tasks.tap()
        let all = app.descendants(matching: .any)["tasks.list.all"].firstMatch
        // The launch transition can eat the first tap. Never tap an already selected tab again.
        if !all.waitForExistence(timeout: 3), app.tabBars.firstMatch.exists, tasks.exists, !tasks.isSelected {
            tasks.tap()
        }
        XCTAssertTrue(all.waitForExistence(timeout: 10))
        if !landing { all.tap() }
        return app
    }

    /// The sample's tasks have no date, and No date starts folded.
    @MainActor
    static func unfoldNoDate(_ app: XCUIApplication) {
        // The heading's name, not the middle of its row (as TasksUITests).
        let noDate = app.descendants(matching: .any)["tasks.group.noDate"].firstMatch
        if noDate.waitForExistence(timeout: 10) { noDate.staticTexts.firstMatch.tap() }
    }
}

/// Review pictures of the Lumen Tasks place: the list with its groups and chips, and the empty state. Runs only when
/// SCREENSHOT_DIR is set; SCREENSHOT_THEME and SCREENSHOT_LANGUAGE choose the look and name the files.
final class LumenTasksShotsUITests: XCTestCase {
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
        // Portrait: a landscape iPad's screenshot comes out turned and cut (ScreenshotUITests).
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
    }

    @MainActor
    func testCaptureSteps() throws {
        let app = LumenTasks.open(language: language, extra: ["-ui.theme", theme], landscape: false)
        LumenTasks.addStep(app, text: language == "ar" ? "تحقق من الوحدات" : language == "nl" ? "Eenheden controleren" : "Check units")
        try capture("steps", app)
    }

    @MainActor
    func testCaptureTasks() throws {
        let app = LumenTasks.open(language: language, extra: ["-ui.theme", theme], landing: true)
        // Portrait after the launch too: the device can still be turned from the test before, while XCUIDevice
        // believes it is upright, so it turns once and back (as LumenPDFShotsUITests ends up doing).
        for turn in [UIDeviceOrientation.landscapeRight, .landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = turn
            Thread.sleep(forTimeInterval: 0.6)
        }
        Thread.sleep(forTimeInterval: 1.5)
        try capture("lists", app)
        app.descendants(matching: .any)["tasks.list.all"].firstMatch.tap()
        let field = app.textFields["tasks.quickAdd.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        // A task for today with its chip, beside the sample's undated ones.
        field.tap()
        field.typeText(language == "ar" ? "سقي الريحان" : language == "nl" ? "Basilicum water geven" : "Water the basil")
        app.buttons["tasks.quickAdd.add"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        // Later and No date start folded: unfolded by their headers, in any language.
        for group in ["noDate", "later"] {
            let header = app.descendants(matching: .any)["tasks.group.\(group)"].firstMatch
            if header.waitForExistence(timeout: 2), header.isHittable { header.staticTexts.firstMatch.tap() }
        }
        Thread.sleep(forTimeInterval: 1)
        try capture("list", app)
        field.tap()
        field.typeText(language == "ar" ? "مراجعة غداً الساعة 5 +thesis" :
                       language == "nl" ? "Lezen morgen om 17:00 +thesis" : "Read tomorrow at 5pm +thesis")
        XCTAssertTrue(app.staticTexts["tasks.quickAdd.preview"].firstMatch.waitForExistence(timeout: 5))
        try capture("preview", app)
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let file = outputDir.appendingPathComponent("\(device)-\(theme)-\(language)-tasks-\(name).png")
        try app.screenshot().pngRepresentation.write(to: file)
    }
}
