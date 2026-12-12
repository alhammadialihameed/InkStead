// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The Lumen Study place (`-lumen.study`, Debug builds) with the sample: today's card starts a session, a deck in the
/// list starts its own, the tools open the timer, and Statistics is one tap away.
final class LumenStudyUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testNewDeckHasNoReviewPercentage() {
        let app = LumenStudy.open()
        let deck = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH 'study.deck.' AND label CONTAINS 'No reviews'"
        )).firstMatch
        LumenStudy.scroll(app, to: deck)
        XCTAssertTrue(deck.waitForExistence(timeout: 5))
        XCTAssertFalse(deck.label.contains("%"))
    }

    @MainActor
    func testTodaysCardStartsASessionAndADeckRowStartsItsOwn() throws {
        let app = LumenStudy.open()
        XCTAssertTrue(app.descendants(matching: .any)["study.hero"].firstMatch.waitForExistence(timeout: 10), "no today card")
        let start = app.buttons["study.start"].firstMatch
        XCTAssertTrue(start.exists, "no Start studying")
        start.tap()
        let flip = app.buttons["study.flip"].firstMatch
        XCTAssertTrue(flip.waitForExistence(timeout: 10), "session not shown")
        flip.tap()
        XCTAssertTrue(app.buttons["study.rate.3"].firstMatch.waitForExistence(timeout: 5), "rating buttons not shown")
        LumenStudy.closeSession(app)

        let deck = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "study.deck.")).firstMatch
        LumenStudy.scroll(app, to: deck)
        deck.tap()
        XCTAssertTrue(flip.waitForExistence(timeout: 10), "the deck's session not shown")
    }

    @MainActor
    func testPracticeWhileCardsAreDue() {
        let app = LumenStudy.open()
        let practice = app.buttons["study.practice"].firstMatch
        XCTAssertTrue(practice.waitForExistence(timeout: 10))
        let start = app.buttons["study.start"].firstMatch
        XCTAssertTrue(start.isEnabled)
        // The sample library starts with new cards only. Review one so the core
        // has a practice card, leaving the other cards due.
        XCTAssertFalse(practice.isEnabled)
        start.tap()
        let flip = app.buttons["study.flip"].firstMatch
        XCTAssertTrue(flip.waitForExistence(timeout: 10))
        flip.tap()
        let good = app.buttons["study.rate.3"].firstMatch
        XCTAssertTrue(good.waitForExistence(timeout: 5))
        good.tap()
        XCTAssertTrue(flip.waitForExistence(timeout: 10))
        LumenStudy.closeSession(app)
        XCTAssertTrue(practice.wait(for: \.isEnabled, toEqual: true, timeout: 10))
        XCTAssertTrue(start.isEnabled)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Study overview"
        shot.lifetime = .keepAlways
        add(shot)
        practice.tap()
        XCTAssertTrue(app.buttons["study.flip"].firstMatch.waitForExistence(timeout: 10))
    }

    @MainActor
    func testTheToolsAndStatistics() throws {
        let app = LumenStudy.open()
        let timer = app.descendants(matching: .any)["study.timer"].firstMatch
        // The lazy grid creates the timer only after it scrolls into view on a phone.
        LumenStudy.scroll(app, to: timer)
        XCTAssertTrue(timer.waitForExistence(timeout: 10), "no Study timer tool")
        timer.tap()
        XCTAssertTrue(app.descendants(matching: .any)["timer.panel"].firstMatch.waitForExistence(timeout: 5), "the timer panel did not open")
        let done = app.buttons["timer.panel.done"].firstMatch
        if done.waitForExistence(timeout: 2) { done.tap() } else { app.swipeDown(velocity: .fast) }
        let statistics = app.descendants(matching: .any)["study.statistics"].firstMatch
        if !statistics.isHittable { app.swipeDown(velocity: .fast) }
        LumenStudy.scroll(app, to: statistics)
        statistics.tap()
        XCTAssertTrue(app.buttons["study.tab.statistics"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["study.tab.statistics"].firstMatch.isSelected, "Statistics did not open")
    }
}

enum LumenStudy {
    @MainActor
    static func open(language: String = "en", extra: [String] = []) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-lumen.fresh", "-demo.seed", "-lumen.study"] + extra + UITestLaunch.fresh(language: language)
        UITestLaunch.silenceLogs(app)
        app.launch()
        if PhoneLibrary.usesTabletShell(app) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 10), "app did not start")
        if PhoneLibrary.usesTabletShell(app) {
            let study = SidebarList.row(app, "sidebar.study")
            XCTAssertTrue(study.waitForExistence(timeout: 5), "Study not in the sidebar")
            study.tap()
        } else {
            let study = PhoneTabs.tab(app, 2)
            study.tap()
            // The first tap can be lost while the launch overlay disappears.
            // Never scroll the Notes list looking for a deck.
            if !study.wait(for: \.isSelected, toEqual: true, timeout: 2), study.isHittable { study.tap() }
            XCTAssertTrue(study.wait(for: \.isSelected, toEqual: true, timeout: 3))
        }
        return app
    }

    @MainActor
    static func closeSession(_ app: XCUIApplication) {
        let close = app.buttons["study.close"].firstMatch
        if close.waitForExistence(timeout: 3) { close.tap() } else { app.typeKey(XCUIKeyboardKey.escape, modifierFlags: []) }
        _ = app.buttons["study.flip"].firstMatch.waitForNonExistence(timeout: 5)
    }

    /// Scrolls the place up until `element` is on the screen and clear of the bottom (the tab bar on an iPhone).
    @MainActor
    static func scroll(_ app: XCUIApplication, to element: XCUIElement) {
        func inView() -> Bool { element.exists && element.isHittable && element.frame.maxY < app.windows.firstMatch.frame.maxY - 110 }
        for _ in 0..<8 where !inView() {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.7))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.35)),
                       withVelocity: .slow, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 0.5)
        }
    }
}

/// Review pictures of the Lumen Study place: the top (today's card, the tools, the last months and the next days) and
/// the decks. Runs only when SCREENSHOT_DIR is set; SCREENSHOT_THEME and SCREENSHOT_LANGUAGE choose the look and name
/// the files.
final class LumenStudyShotsUITests: XCTestCase {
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

    @MainActor
    func testCaptureStudy() throws {
        let app = LumenStudy.open(language: language, extra: ["-ui.theme", theme])
        // Portrait for the picture: a landscape iPad's screenshot comes out turned and cut (ScreenshotUITests).
        for turn in [UIDeviceOrientation.landscapeRight, .landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = turn
            Thread.sleep(forTimeInterval: 0.6)
        }
        XCTAssertTrue(app.descendants(matching: .any)["study.hero"].firstMatch.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        try capture("home", app)
        let deck = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "study.deck.")).firstMatch
        LumenStudy.scroll(app, to: deck)
        Thread.sleep(forTimeInterval: 0.5)
        try capture("decks", app)
        app.swipeUp()
        try capture("retention", app)
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let file = outputDir.appendingPathComponent("\(device)-\(theme)-\(language)-study-\(name).png")
        try app.screenshot().pngRepresentation.write(to: file)
    }
}
