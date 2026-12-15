// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Lumen Settings (`-lumen.settings`, Debug builds): the list of groups with their tiles, the theme card, the app lock
/// rows, search, and Settings › Developer with the Lumen switches, on an iPad (landscape) and an iPhone. The rows keep
/// the classic identifiers, so the classic tests' steps work here too.
final class LumenSettingsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    private func phone() throws -> XCUIApplication {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "These routes use the iPhone tab bar and settings sheet.")
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(keepCrashes: true).filter { $0 != "-library.reset" && $0 != "-perf.noWarmEditor" } + ["-ui.startup", "library"]
        app.launchArguments += ["-lumen.settings", "-lumen.shell", "-lumen.today", "-lumen.notebook"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        if app.buttons["editor.back"].firstMatch.exists { app.buttons["editor.back"].firstMatch.tap() }
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 20))
        return app
    }

    @MainActor
    func testPhoneTabReturnKeepsNotesPosition() throws {
        let app = try phone()
        func tab(_ name: String) -> XCUIElement {
            app.tabBars.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@", "lumen.tab." + name.lowercased(), name)).firstMatch
        }
        let notes = tab("Notes")
        let today = tab("Today")
        let list = app.collectionViews.firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        let marker = app.descendants(matching: .any)["notes.trash"].firstMatch
        XCTAssertTrue(marker.waitForExistence(timeout: 5))
        for pass in 0..<4 {
            let start = ProcessInfo.processInfo.systemUptime
            list.swipeUp()
            // Reveal the minimized bar without returning the list to its top.
            if !today.exists || !today.isHittable {
                let origin = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
                origin.press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: 0, dy: 105)), withVelocity: .slow, thenHoldForDuration: 0.3)
                if !today.exists || !today.isHittable { list.swipeDown() }
            }
            XCTAssertTrue(today.wait(for: \.isHittable, toEqual: true, timeout: 3))
            let y = marker.frame.midY
            let scrolled = ProcessInfo.processInfo.systemUptime
            today.tap()
            if !today.wait(for: \.isSelected, toEqual: true, timeout: 1), today.isHittable { today.tap() }
            XCTAssertTrue(today.wait(for: \.isSelected, toEqual: true, timeout: 3))
            notes.tap()
            if !notes.wait(for: \.isSelected, toEqual: true, timeout: 1), notes.isHittable { notes.tap() }
            XCTAssertTrue(notes.wait(for: \.isSelected, toEqual: true, timeout: 3))
            XCTAssertEqual(marker.frame.midY, y, accuracy: 3)
            print("Phone route \(pass): scroll \(scrolled - start), round trip \(ProcessInfo.processInfo.systemUptime - scrolled)")
            list.swipeDown()
        }
    }

    @MainActor
    func testPhoneNotesScrollHitches() throws {
        let app = try phone()
        let list = app.collectionViews.firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        let options = XCTMeasureOptions()
        options.iterationCount = 3
        measure(metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric], options: options) {
            list.swipeUp()
            list.swipeDown()
        }
    }

    @MainActor
    func testPhoneSettingsCanCloseAfterStudySyncAndExport() throws {
        let app = try phone()
        for (group, row) in [("study", "settings.studyReminder"), ("sync", "settings.done"), ("backup", "backup.export")] {
            openGroup(app, "settings.group." + group)
            let control = app.descendants(matching: .any)[row].firstMatch
            if group == "backup" { app.swipeUp() }
            XCTAssertTrue(control.waitForExistence(timeout: 5))
            app.swipeUp()
            let done = app.buttons["settings.done"].firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 5))
            done.tap()
            XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 5))
        }
    }

    @MainActor
    func testPhoneMoreToolsCannotMoveAbovePens() throws {
        let app = try phone()
        openGroup(app, "settings.group.toolbar")
        let more = app.descendants(matching: .any)["toolbar.on.more"].firstMatch
        let pen = app.descendants(matching: .any)["toolbar.on.pencil"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        XCTAssertTrue(pen.exists)
        more.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5))
            .press(forDuration: 0.6, thenDragTo: pen.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)))
        XCTAssertGreaterThan(more.frame.minY, pen.frame.maxY)
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func testAppearanceShowsTheThemeCard() {
        let app = launch()
        openGroup(app, "settings.group.appearance")
        let segments = app.descendants(matching: .any)["settings.theme.segments"].firstMatch
        XCTAssertTrue(segments.waitForExistence(timeout: 5), "no theme segments")
        XCTAssertTrue(app.descendants(matching: .any)["settings.theme.paper"].firstMatch.exists, "no Warm paper look")
        // Dark, then back to Automatic: the theme follows, through the theme crossfade.
        app.buttons["Dark"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Dark"].firstMatch.wait(for: \.isSelected, toEqual: true, timeout: 5))
        app.buttons["Automatic"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Automatic"].firstMatch.wait(for: \.isSelected, toEqual: true, timeout: 5))
    }

    @MainActor
    func testPrivacyKeepsTheAppLockRows() {
        let app = launch()
        openGroup(app, "settings.group.privacy")
        XCTAssertTrue(app.descendants(matching: .any)["applock.toggle"].firstMatch.waitForExistence(timeout: 5), "no Lock Inkstead")
        XCTAssertTrue(app.descendants(matching: .any)["applock.after"].firstMatch.exists, "no Lock after")
        XCTAssertTrue(app.descendants(matching: .any)["applock.quickCapture"].firstMatch.exists, "no quick capture row")
    }

    @MainActor
    func testSearchFindsASettingAndOpensIt() {
        let app = launch()
        app.buttons["settings.open"].firstMatch.tap()
        let field = settingsSearchField(app)
        XCTAssertTrue(app.buttons["settings.group.general"].firstMatch.waitForExistence(timeout: 5))
        for _ in 0..<4 where !(field.exists && field.isHittable) {
            app.buttons["settings.group.general"].firstMatch.swipeDown(velocity: .slow)
            _ = field.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("lock after")
        let hit = app.buttons["settings.search.hit"].firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: 5), "no result for Lock after")
        hit.tap()
        XCTAssertTrue(app.descendants(matching: .any)["applock.after"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testDeveloperListsActiveAreasWithoutSwitches() {
        let app = launch()
        app.buttons["settings.open"].firstMatch.tap()
        let developer = app.buttons["settings.developer"].firstMatch
        scrollTo(developer, in: app)
        XCTAssertTrue(developer.exists, "no Developer in a Debug build")
        developer.tap()
        let areas = app.descendants(matching: .any)
        XCTAssertTrue(areas["developer.lumen.shell"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.switches["developer.lumen.shell"].exists)
        let extra = areas["developer.lumen.extraPlaces"].firstMatch
        for _ in 0..<8 where !extra.isHittable {
            let rows = areas.matching(NSPredicate(format: "identifier BEGINSWITH %@", "developer.lumen."))
                .allElementsBoundByIndex.filter { $0.isHittable }
            guard !rows.isEmpty else { break }
            rows[rows.count / 2].swipeUp()
        }
        XCTAssertTrue(extra.exists)
    }

    @MainActor
    func testNewsFromAbout() {
        let app = launch()
        openGroup(app, "settings.about")
        let link = app.buttons["about.news"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.tap()
        XCTAssertTrue(app.staticTexts["about.news.graph"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testHelpFromAbout() {
        let app = launch()
        openGroup(app, "settings.about")
        let link = app.buttons["about.help"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.tap()
        XCTAssertTrue(app.staticTexts["about.help.mentions"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    private func launch() -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh() + ["-lumen.fresh", "-lumen.settings"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        // Settings is in the sidebar in the tablet shell, which can be hidden.
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 10) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "app did not start")
        return app
    }

    /// Opens Settings and the group `id`: beside the list on an iPad, pushed on a phone.
    @MainActor
    private func openGroup(_ app: XCUIApplication, _ id: String) {
        app.buttons["settings.open"].firstMatch.tap()
        let group = app.buttons[id].firstMatch
        scrollTo(group, in: app)
        XCTAssertTrue(group.waitForExistence(timeout: 5), "\(id) is not in Settings")
        group.tap()
    }

    /// Swipes the list of groups until `element` is hittable.
    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<8 where !(element.exists && element.isHittable) {
            // A short swipe starting on General can activate that row instead.
            let list = app.collectionViews["lumen.settings.list"].firstMatch
            if list.exists { list.swipeUp() } else { app.swipeUp() }
            _ = element.waitForExistence(timeout: 1)
        }
    }
}

/// Review pictures of Lumen Settings and its lock cover, as PNG files: the list with Appearance, Privacy, a search and
/// the lock cover. Runs only when SCREENSHOT_DIR is set (TEST_RUNNER_SCREENSHOT_DIR); SCREENSHOT_THEME (light, dark)
/// and SCREENSHOT_LANGUAGE (en, ar) choose the look, and name the files.
final class LumenSettingsShotsUITests: XCTestCase {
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
    func testCaptureLumenSettings() throws {
        // Portrait: a landscape iPad's screenshot comes out turned and cut (ScreenshotUITests).
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(language: language) + ["-lumen.fresh", "-lumen.settings", "-ui.theme", theme]
        UITestLaunch.silenceLogs(app)
        app.launch()
        let settings = app.buttons["settings.open"].firstMatch
        // Portrait keeps the sidebar hidden: shown with its toggle (also in Arabic), then Settings scrolled to in it.
        if !(settings.waitForExistence(timeout: 10) && settings.isHittable) {
            let toggle = app.buttons.matching(NSPredicate(format: "identifier == 'ToggleSidebar' OR label IN %@",
                                                          ["Show Sidebar", "إظهار الشريط الجانبي"])).firstMatch
            if toggle.exists { toggle.tap() }
            _ = app.buttons["sidebar.allNotes"].firstMatch.waitForExistence(timeout: 3)
        }
        if !(settings.exists && settings.isHittable), pad { _ = SidebarList.row(app, "settings.open") }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "app did not start")
        settings.tap()
        XCTAssertTrue(app.buttons["settings.group.general"].firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        if !pad { try capture("list", app) }

        open(app, "settings.group.appearance")
        XCTAssertTrue(app.descendants(matching: .any)["settings.theme.segments"].firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        let keepLight = app.descendants(matching: .any)["settings.darkPages"].firstMatch
        let paper = app.descendants(matching: .any)["settings.theme.paper"].firstMatch
        XCTAssertTrue(keepLight.exists && paper.exists)
        XCTAssertLessThan(keepLight.frame.minY, paper.frame.minY)
        try capture("appearance", app)
        let icons = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'settings.icon.'"))
        let last = app.buttons["settings.icon.OneStroke"].firstMatch
        // On an iPad the page's list beside the groups, found by the theme segments it holds; on an iPhone the page
        // fills the window, and the query lost the list between the check and the swipe, so the window scrolls.
        let detail = app.collectionViews.containing(.any, identifier: "settings.theme.segments").firstMatch
        for _ in 0..<4 where !last.isHittable {
            if pad, detail.exists { detail.swipeUp(velocity: .slow) } else { app.windows.firstMatch.swipeUp(velocity: .slow) }
        }
        if last.isHittable {
            XCTAssertEqual(icons.count, 5)
            XCTAssertEqual(icons.allElementsBoundByIndex.filter { $0.isSelected }.count, 1)
            try capture("app-icons", app)
        }
        back(app, pad: pad)

        open(app, "settings.group.audio")
        let quality = app.descendants(matching: .any)["audio.settings.quality"].firstMatch
        XCTAssertTrue(quality.waitForExistence(timeout: 5))
        try capture("audio", app)
        let speech = app.descendants(matching: .any)["settings.speech"].firstMatch
        for _ in 0..<4 where !speech.exists { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(speech.waitForExistence(timeout: 5))
        back(app, pad: pad)
        open(app, "settings.group.ai")
        XCTAssertTrue(app.descendants(matching: .any)["ai.settings.enabled"].firstMatch.waitForExistence(timeout: 5))
        try capture("ai", app)
        back(app, pad: pad)

        open(app, "settings.group.privacy")
        XCTAssertTrue(app.descendants(matching: .any)["applock.toggle"].firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        try capture("privacy", app)
        back(app, pad: pad)

        let field = settingsSearchField(app)
        // The field sits above the list and scrolls away with it.
        for _ in 0..<4 where !(field.exists && field.isHittable) {
            app.buttons["settings.group.general"].firstMatch.swipeDown(velocity: .slow)
            _ = field.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(language == "ar" ? "قفل" : "lock")
        XCTAssertTrue(app.buttons["settings.search.hit"].firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        try capture("search", app)

        app.terminate()
        app.launch()
        if !(settings.waitForExistence(timeout: 5) && settings.isHittable) { LibraryTestSteps.showSidebar(app) }
        if pad { _ = SidebarList.row(app, "settings.open") }
        settings.tap()
        open(app, "settings.about")
        let news = app.buttons["about.news"].firstMatch
        XCTAssertTrue(news.waitForExistence(timeout: 5))
        news.tap()
        XCTAssertTrue(app.staticTexts["about.news.graph"].firstMatch.waitForExistence(timeout: 5))
        try capture("news", app)

        app.terminate()
        app.launch()
        if !(settings.waitForExistence(timeout: 5) && settings.isHittable) { LibraryTestSteps.showSidebar(app) }
        if pad { _ = SidebarList.row(app, "settings.open") }
        settings.tap()
        open(app, "settings.about")
        let help = app.buttons["about.help"].firstMatch
        XCTAssertTrue(help.waitForExistence(timeout: 5))
        help.tap()
        XCTAssertTrue(app.staticTexts["about.help.mentions"].firstMatch.waitForExistence(timeout: 5))
        try capture("help", app)

        // The lock cover: launched with the app lock on, before the automatic prompt.
        app.terminate()
        app.launchArguments += ["-privacy.appLock", #""{\"after\":0,\"on\":true,\"quickCapture\":true}""#,
                                "-applock.fakeAuth", "YES", "-applock.skipAutomaticPrompt"]
        app.launch()
        XCTAssertTrue(app.buttons["applock.unlock"].firstMatch.waitForExistence(timeout: 15))
        sleep(1)
        try capture("lock", app)
    }

    @MainActor
    private func open(_ app: XCUIApplication, _ id: String) {
        let group = app.buttons[id].firstMatch
        for _ in 0..<8 where !(group.exists && group.isHittable) {
            // A short swipe starting on General can activate that row instead.
            let list = app.collectionViews["lumen.settings.list"].firstMatch
            if list.exists { list.swipeUp() } else { app.swipeUp() }
            _ = group.waitForExistence(timeout: 1)
        }
        group.tap()
    }

    /// Back to the list on a phone; an iPad keeps the list beside the page.
    @MainActor
    private func back(_ app: XCUIApplication, pad: Bool) {
        guard !pad else { return }
        app.navigationBars.buttons.element(boundBy: 0).tap()
        _ = app.buttons["settings.group.general"].firstMatch.waitForExistence(timeout: 5)
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let file = outputDir.appendingPathComponent("\(device)-\(theme)-\(language)-\(name).png")
        try app.screenshot().pngRepresentation.write(to: file)
    }
}

/// Settings' search field: Lumen's own field in the iPad sidebar (`settings.search.field`), the system's search field
/// on a phone.
@MainActor
func settingsSearchField(_ app: XCUIApplication) -> XCUIElement {
    let own = app.descendants(matching: .any)["settings.search.field"].firstMatch
    if UIDevice.current.userInterfaceIdiom == .pad { return own }
    return own.waitForExistence(timeout: 2) ? own : app.searchFields.matching(
        NSPredicate(format: "identifier != 'library.search'")
    ).firstMatch
}
