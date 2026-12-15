// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The remaining screens in Lumen (`-lumen.extras`, Debug builds): Trash with its rows and their Restore and Delete,
/// the toast after a restore, the template gallery, Backups, the crash question (Settings › Privacy › Crash reports ›
/// Preview the question) and the encrypted notes' lock screen (`-extras.unlockPreview`). The same identifiers as the
/// classic screens; in portrait (a landscape iPad's screen comes out turned on this simulator, AccessibilityUITests).
final class LumenExtrasUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testEmptyTrashIsBelowItemsAndCanBeCancelled() {
        let app = LumenExtras.launch(extra: ["-demo.seed"])
        _ = LumenExtras.trashANote(app)
        LumenExtras.openTrash(app)
        let item = app.descendants(matching: .any)["trash.item"].firstMatch
        let empty = app.buttons["trash.empty"].firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(empty.frame.minY, item.frame.minY)
        empty.tap()
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()
        XCTAssertTrue(item.waitForExistence(timeout: 5))
    }

    @MainActor
    func testRestoreAllCountsAnUnprotectedNote() {
        let app = LumenExtras.launch(extra: ["-demo.seed"])
        _ = LumenExtras.trashANote(app)
        LumenExtras.openTrash(app)
        let all = app.buttons["trash.restoreAll"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 10))
        all.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'To restore 1 · To skip 0'"))
            .firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testRestoreAllRequiresConfirmationAndReportsTheNote() {
        let app = LumenExtras.launch(extra: ["-demo.seed"])
        let name = LumenExtras.trashANote(app)
        LumenExtras.openTrash(app)
        let all = app.buttons["trash.restoreAll"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 10))
        all.tap()
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()
        XCTAssertTrue(all.wait(for: \.isHittable, toEqual: true, timeout: 5))
        all.tap()
        let confirm = app.buttons["Restore"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let result = app.descendants(matching: .any)["trash.restored"].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertTrue(result.label.contains(name))
        XCTAssertFalse(all.exists)
    }

    @MainActor
    func testTrashRowsRestoreWithTheirToast() {
        let app = LumenExtras.launch(extra: ["-demo.seed"])
        let name = LumenExtras.trashANote(app)
        LumenExtras.openTrash(app)
        let row = app.descendants(matching: .any).matching(identifier: "trash.item")
            .matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "\(name) is not in the trash")
        XCTAssertTrue(app.descendants(matching: .any)["trash.footer"].firstMatch.exists, "no line on the 30 days")
        XCTAssertTrue(app.descendants(matching: .any)["trash.delete"].firstMatch.exists,
                      "no Delete permanently on the row: \(row.debugDescription)")
        let restore = app.buttons["trash.restore"].firstMatch
        XCTAssertTrue(restore.exists, "no Restore on the row")
        restore.tap()
        let toast = app.descendants(matching: .any)["library.toast"].firstMatch
        XCTAssertTrue(toast.waitForExistence(timeout: 5), "no toast after Restore")
        XCTAssertGreaterThanOrEqual(toast.frame.height, 47.5, "the Lumen toast is at least 48 high")
        XCTAssertTrue(app.buttons["toast.action"].firstMatch.exists, "no Undo in the toast")
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "\(name) stayed in the trash")
    }

    @MainActor
    func testTheCrashQuestionKeepsItsChoices() {
        let app = LumenExtras.launch()
        LumenExtras.openCrashPreview(app)
        for id in ["crash.send", "crash.notNow", "crash.always"] {
            XCTAssertTrue(app.descendants(matching: .any)[id].firstMatch.waitForExistence(timeout: 5), "no \(id)")
        }
        app.buttons["crash.notNow"].firstMatch.tap()
        XCTAssertTrue(app.buttons["crash.send"].firstMatch.waitForNonExistence(timeout: 5), "Not now did not close the preview")
    }

    @MainActor
    func testTheEncryptedNotesLockAsksForThePassword() {
        let app = LumenExtras.launch(extra: ["-extras.unlockPreview"], keepCrashes: true)
        XCTAssertTrue(app.descendants(matching: .any)["lock.password"].firstMatch.waitForExistence(timeout: 10), "no password field")
        XCTAssertFalse(app.buttons["lock.unlock"].firstMatch.isEnabled, "Unlock before a password")
    }

    @MainActor
    func testTheTemplateGalleryAndBackupsOpen() {
        let app = LumenExtras.launch()
        LumenExtras.openTemplates(app)
        XCTAssertTrue(app.buttons["template.card.Blank"].firstMatch.waitForExistence(timeout: 5), "no Blank card")
        app.buttons["template.close"].firstMatch.tap()
        LumenExtras.openSettingsGroup(app, "settings.group.backup")
        // Not set up in a fresh library: the page starts with "No backup yet".
        XCTAssertTrue(app.descendants(matching: .any)["backup.none"].firstMatch.waitForExistence(timeout: 5), "Backups did not open")
    }
}

enum LumenExtras {
    @MainActor
    static func launch(language: String = "en", theme: String? = nil, extra: [String] = [], keepCrashes: Bool = false) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-lumen.extras"] + extra + UITestLaunch.fresh(language: language, keepCrashes: keepCrashes)
            + (theme.map { ["-ui.theme", $0] } ?? [])
        UITestLaunch.silenceLogs(app)
        app.launch()
        return app
    }

    /// Moves the first Markdown note to the trash from its item menu; returns its name.
    @MainActor
    static func trashANote(_ app: XCUIApplication) -> String {
        LibraryTestSteps.showAllNotes(app)
        let note = app.buttons["library.note"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 15), "no note in All notes")
        let name = note.label.components(separatedBy: ", ").first ?? note.label
        note.press(forDuration: 1.2)
        let moveToTrash = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@ OR label == %@",
                                                           "item.trash", "Move to trash", "نقل إلى سلة المهملات")).firstMatch
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'item.'"))
        for _ in 0..<6 where !(moveToTrash.waitForExistence(timeout: 1) && moveToTrash.isHittable) {
            guard let visible = rows.allElementsBoundByIndex.last(where: { $0.exists && $0.isHittable }) else { break }
            visible.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(moveToTrash.exists && moveToTrash.isHittable, "no Move to trash in the item menu")
        moveToTrash.tap()
        return name
    }

    @MainActor
    static func openTrash(_ app: XCUIApplication) {
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            SidebarList.row(app, "sidebar.trash").tap()
            return
        }
        let search = app.buttons["notes.search"].firstMatch
        for _ in 0..<3 where !search.waitForExistence(timeout: 2) { PhoneLibrary.back(app) }
        let trash = app.buttons["notes.trash"].firstMatch
        let list = app.collectionViews.containing(NSPredicate(format: "identifier BEGINSWITH 'notes.'")).firstMatch
        for _ in 0..<6 where !(trash.exists && trash.isHittable) {
            guard list.exists else { break }
            list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
                .press(forDuration: 0.1, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)))
            _ = trash.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(trash.exists, "no Trash on the Notes tab")
        trash.tap()
    }

    @MainActor
    static func openSettingsGroup(_ app: XCUIApplication, _ id: String) {
        let settings = app.buttons["settings.open"].firstMatch
        if !(settings.waitForExistence(timeout: 10) && settings.isHittable) {
            if PhoneLibrary.usesTabletShell(app) { LibraryTestSteps.showSidebar(app) } else { PhoneTabs.tab(app, 0).tap() }
        }
        if !(settings.exists && settings.isHittable), PhoneLibrary.usesTabletShell(app) { _ = SidebarList.row(app, "settings.open") }
        settings.tap()
        let group = app.buttons[id].firstMatch
        for _ in 0..<8 where !(group.waitForExistence(timeout: 1) && group.isHittable) {
            let anchor = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "settings.group.")).firstMatch
            if anchor.exists { anchor.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
        }
        XCTAssertTrue(group.exists, "\(id) is not in Settings")
        group.tap()
    }

    /// Settings › Privacy › Crash reports › Preview the question.
    @MainActor
    static func openCrashPreview(_ app: XCUIApplication) {
        openSettingsGroup(app, "settings.group.privacy")
        let row = app.descendants(matching: .any)["settings.crashReports"].firstMatch
        for _ in 0..<8 where !(row.waitForExistence(timeout: 1) && row.isHittable) { app.swipeUp(velocity: .slow) }
        row.tap()
        let preview = app.buttons["crash.previewPrompt"].firstMatch
        for _ in 0..<6 where !(preview.waitForExistence(timeout: 1) && preview.isHittable) { app.swipeUp(velocity: .slow) }
        preview.tap()
    }

    @MainActor
    static func openTemplates(_ app: XCUIApplication) {
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneTabs.tab(app, 1).tap()
            let allNotes = app.buttons["notes.allNotes"].firstMatch
            if allNotes.waitForExistence(timeout: 5) { allNotes.tap() }
        }
        LibraryTestSteps.newItem(app, "new.fromTemplate").tap()
        XCTAssertTrue(app.buttons["template.close"].firstMatch.waitForExistence(timeout: 10), "no template gallery")
    }
}

/// Review pictures of the Lumen extras: Trash, the toast after a restore, the template gallery, Backups, the crash
/// question and the encrypted notes' lock. Runs only when SCREENSHOT_DIR is set (TEST_RUNNER_SCREENSHOT_DIR);
/// SCREENSHOT_THEME (light, dark) and SCREENSHOT_LANGUAGE (en, ar) choose the look and name the files.
final class LumenExtrasShotsUITests: XCTestCase {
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
    func testCaptureLumenExtras() throws {
        var app = LumenExtras.launch(language: language, theme: theme, extra: ["-demo.seed"])
        _ = LumenExtras.trashANote(app)
        LumenExtras.openTrash(app)
        XCTAssertTrue(app.descendants(matching: .any)["trash.item"].firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        try capture("1-trash", app)
        app.buttons["trash.restore"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["library.toast"].firstMatch.waitForExistence(timeout: 5))
        try capture("2-toast", app)

        app.terminate()
        app = LumenExtras.launch(language: language, theme: theme, extra: ["-demo.seed"])
        _ = LumenExtras.trashANote(app)
        LumenExtras.openTrash(app)
        let all = app.buttons["trash.restoreAll"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 10))
        all.tap()
        let confirm = app.buttons[language == "ar" ? "استعادة" : language == "nl" ? "Zet terug" : "Restore"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        try capture("restore-all", app)
        confirm.tap()
        XCTAssertTrue(app.descendants(matching: .any)["trash.restored"].firstMatch.waitForExistence(timeout: 5))
        try capture("restore-results", app)

        app.terminate()
        app = LumenExtras.launch(language: language, theme: theme)
        LumenExtras.openTemplates(app)
        sleep(1)
        try capture("3-templates", app)
        app.buttons["template.close"].firstMatch.tap()
        LumenExtras.openSettingsGroup(app, "settings.group.backup")
        sleep(1)
        try capture("4-backups", app)

        app.terminate()
        app = LumenExtras.launch(language: language, theme: theme)
        LumenExtras.openCrashPreview(app)
        XCTAssertTrue(app.buttons["crash.send"].firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        try capture("5-crash", app)

        app.terminate()
        try captureUnlock()
    }

    @MainActor
    func testCaptureRestoreCounts() throws {
        let app = LumenExtras.launch(language: language, theme: theme, extra: ["-demo.seed"])
        _ = LumenExtras.trashANote(app)
        _ = LumenExtras.trashANote(app)
        LumenExtras.openTrash(app)
        let all = app.buttons["trash.restoreAll"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 10))
        all.tap()
        XCTAssertTrue(app.buttons[language == "ar" ? "استعادة" : language == "nl" ? "Zet terug" : "Restore"]
            .firstMatch.waitForExistence(timeout: 5))
        try capture("restore-skip-counts", app)
    }

    @MainActor
    func testCaptureUnlock() throws { try captureUnlock() }

    @MainActor
    private func captureUnlock() throws {
        let app = LumenExtras.launch(language: language, theme: theme, extra: ["-extras.unlockPreview"])
        XCTAssertTrue(app.descendants(matching: .any)["lock.password"].firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        try capture("6-unlock", app)
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let look = language == "ar" ? "ar-\(theme)" : theme
        try app.screenshot().pngRepresentation.write(to: outputDir.appendingPathComponent("\(device)-\(look)-\(name).png"))
    }
}
