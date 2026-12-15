// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The app-only gaps of flows 1, 6, 8 and 11 on iPad: the empty library's
/// heading and four quick actions (no Scan), the settings that follow you (text size, tap
/// timeout, the study reminder, Restore defaults), the tips seen, the core's
/// crates under Licenses, quick mode over the page and tape's "Study them
/// now". With SCREENSHOT_DIR it saves the screens.
final class AppOnlyScreensUITests: XCTestCase {
    private var outputDir: URL?
    /// SCREENSHOT_LANGUAGE (en, nl or ar); the words checked are English.
    private var language = "en"
    private var english: Bool { language == "en" }

    override func setUpWithError() throws {
        continueAfterFailure = false
        language = ProcessInfo.processInfo.environment["SCREENSHOT_LANGUAGE"] ?? "en"
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            outputDir = URL(fileURLWithPath: dir, isDirectory: true)
            try FileManager.default.createDirectory(at: outputDir!, withIntermediateDirectories: true)
        }
    }

    /// Flow 1 `empty`: the heading and the four quick actions; Scan is in New › More, not here (decision 9).
    @MainActor
    func testEmptyLibraryQuickActions() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the library start is checked on iPad")
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(language: language)
        UITestLaunch.silenceLogs(app)
        app.launch()

        // The sample goes to the trash, so the library is empty.
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        if english {
            // The sort button says "Date edited" in the design, "Last edited" before.
            let order = ["Date edited", "Last edited"].contains { app.buttons[$0].firstMatch.exists || app.staticTexts[$0].firstMatch.exists }
            XCTAssertTrue(order, "the library is not in the order Date edited")
        }
        notebook.press(forDuration: 1.2)
        // "Move to trash" in the design's item menu, "Delete" before.
        let delete = app.buttons.matching(NSPredicate(format: "label IN %@", ["Move to trash", "Delete"])).firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "no Move to trash in the menu")
        delete.tap()
        let record = app.buttons["start.record"].firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 10), "the empty library did not show")
        XCTAssertFalse(app.buttons["start.scan"].firstMatch.exists, "Scan is still among the quick actions")
        for id in ["start.newNotebook", "start.quickNote", "start.import"] {
            XCTAssertTrue(app.buttons[id].firstMatch.exists, "\(id) is not among the quick actions")
        }
        let heading = app.descendants(matching: .any).matching(identifier: "start.heading").firstMatch
        XCTAssertTrue(heading.exists, "no heading over the quick actions")
        if english { XCTAssertTrue(app.staticTexts["Start your library"].firstMatch.exists, "the heading is not Start your library") }
        sleep(1)
        shot("library-empty", app)

        // Record starts a recording in Voice notes, after the microphone is allowed.
        // The system's alert is in the simulator's own language (the app's is set by the test):
        // Allow is its last button whatever it says.
        addUIInterruptionMonitor(withDescription: "Microphone") { alert in
            let buttons = alert.buttons
            guard buttons.count > 0 else { return false }
            buttons.element(boundBy: buttons.count - 1).tap()
            return true
        }
        record.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        if alert.waitForExistence(timeout: 5), alert.buttons.count > 0 {
            alert.buttons.element(boundBy: alert.buttons.count - 1).tap()
        }
        let cancel = app.buttons["voice.cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), "Record did not start a recording")
        sleep(2)
        shot("voice-recording", app)
        cancel.tap()
    }

    /// Flow 8 and 11: the settings pages this round changes.
    @MainActor
    func testSettingsPages() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the settings are checked on iPad")
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(language: language) + ["-ui.tips.seen", "(undo, lasso)"]
        UITestLaunch.silenceLogs(app)
        app.launch()

        let settings = app.buttons["settings.open"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 15), "app did not start")
        shot("library", app)
        settings.tap()

        func open(_ id: String) {
            let group = app.buttons[id].firstMatch
            // The groups are a List on the iPad (the split view's sidebar): rows past the bottom, About last, are
            // only made once scrolled to. Swipe the list itself, not the page beside it.
            for _ in 0..<4 where !group.waitForExistence(timeout: 2) {
                let anchor = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "settings.group.")).firstMatch
                if anchor.exists { anchor.swipeUp(velocity: .slow) } else { app.swipeUp() }
            }
            XCTAssertTrue(group.waitForExistence(timeout: 5), "\(id) missing")
            group.tap()
            sleep(1)
        }
        // The group's page, not the list of groups beside it: app.swipeUp() lands in the middle of
        // the window, which is that list, and the page stayed where it was.
        func scrollDown(_ times: Int = 3) {
            let window = app.windows.firstMatch
            let groups = app.buttons["settings.group.general"].firstMatch
            // Beside the list: to its right, or to its left in a right-to-left language.
            let rtl = groups.exists && groups.frame.midX > window.frame.midX
            let x = !groups.exists ? window.frame.midX
                : rtl ? max(groups.frame.minX - 160, window.frame.minX + 40)
                : min(groups.frame.maxX + 160, window.frame.maxX - 40)
            let dx = x / window.frame.width
            for _ in 0..<times {
                window.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.8))
                    .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.3)))
            }
            sleep(1)
        }

        open("settings.group.general")
        scrollDown()
        if english { XCTAssertTrue(app.staticTexts["Tips you have seen"].firstMatch.exists, "no Tips you have seen") }
        shot("settings-general-tips", app)
        open("settings.group.appearance")
        scrollDown()
        XCTAssertTrue(app.sliders["Text size"].firstMatch.exists, "no Text size in Appearance")
        shot("settings-appearance", app)
        open("settings.group.gestures")
        XCTAssertTrue(app.buttons["settings.tapTimeout"].firstMatch.exists, "no Tap timeout")
        shot("settings-gestures", app)
        open("settings.group.markdown")
        let restore = app.buttons["settings.restore.markdown"].firstMatch
        XCTAssertTrue(restore.waitForExistence(timeout: 5), "no Restore Markdown defaults")
        shot("settings-markdown", app)
        restore.tap()
        let confirm = app.buttons["Restore"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Restore asks first")
        shot("settings-markdown-restore", app)
        confirm.tap()
        open("settings.group.audio")
        scrollDown(4)
        XCTAssertTrue(app.buttons["settings.restore.audio"].firstMatch.exists, "no Restore Audio and AI defaults")
        shot("settings-audio", app)
        open("settings.group.study")
        let reminder = app.switches["settings.studyReminder"].firstMatch
        XCTAssertTrue(reminder.waitForExistence(timeout: 5), "no Daily reminder")
        shot("settings-study", app)
        open("settings.group.accessibility")
        shot("settings-accessibility", app)
        open("settings.about")
        let licenses = app.buttons["about.licenses"].firstMatch
        XCTAssertTrue(licenses.waitForExistence(timeout: 5), "Licenses missing")
        shot("settings-about", app)
        licenses.tap()
        sleep(1)
        // The list draws rows as they come on screen; the packages above the core's section grew, so scroll until its
        // first crate is there rather than a fixed number of times.
        let firstCrate = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "adler2 ")).firstMatch
        for _ in 0..<8 where !firstCrate.waitForExistence(timeout: 1) { scrollDown(1) }
        XCTAssertTrue(firstCrate.waitForExistence(timeout: 5), "the core's crates are not listed")
        shot("settings-licenses", app)
    }

    /// Flow 6: quick mode over the page and tape's Study them now.
    @MainActor
    func testQuickModeAndTape() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the card makers are checked on iPad")
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always"]
        app.launchArguments += UITestLaunch.fresh(language: language)
        UITestLaunch.silenceLogs(app)
        app.launch()

        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "canvas not shown")

        func drag(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) {
            EditorPage.point(canvas, x0, y0)
                .press(forDuration: 0.1, thenDragTo: EditorPage.point(canvas, x1, y1))
        }
        // A question and an answer in "handwriting".
        drag(0.3, 0.2, 0.55, 0.22)
        drag(0.3, 0.32, 0.5, 0.34)
        sleep(1)

        // The card panel, then quick mode: the panel gives way to the pill.
        let lassoCards = app.buttons["editor.lassoCards"].firstMatch
        XCTAssertTrue(lassoCards.waitForExistence(timeout: 5), "Lasso picks cards not in the title bar")
        lassoCards.tap()
        EditorPage.point(canvas, 0.42, 0.21).tap()
        let quick = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", "Quick mode")).firstMatch
        XCTAssertTrue(quick.waitForExistence(timeout: 5), "no Quick mode switch in the card panel")
        if !quick.isHittable { app.swipeUp() }
        // The switch itself, at the row's trailing end: the middle of the row is its label, and a
        // tap there does not turn the switch on in this panel.
        // (Its leading end in a right-to-left language.)
        let rtl = ["ar", "he", "fa", "ur"].contains(language)
        quick.coordinate(withNormalizedOffset: CGVector(dx: rtl ? 0.08 : 0.92, dy: 0.5)).tap()
        let quickDone = app.buttons["quick.done"].firstMatch
        XCTAssertTrue(quickDone.waitForExistence(timeout: 5), "quick mode is not over the page")
        XCTAssertEqual(app.staticTexts["quick.line"].firstMatch.label, "Now lasso its answer")
        // The answer: a card is made at once and shows under Made here.
        EditorPage.point(canvas, 0.40, 0.33).tap()
        let made = app.staticTexts["Made here"].firstMatch
        XCTAssertTrue(made.waitForExistence(timeout: 8), "the card did not show under Made here")
        XCTAssertEqual(app.staticTexts["quick.count"].firstMatch.label, "1 card")
        sleep(1)
        shot("quick-mode", app)
        quickDone.tap()
        sleep(1)

        // Tape: two strips, the tape card, then cards and Study them now.
        app.buttons["tool.more"].firstMatch.tap()
        let tape = app.buttons["tool.tape"].firstMatch
        XCTAssertTrue(tape.waitForExistence(timeout: 5), "tape not in More tools")
        tape.tap()
        // On the window, above the tool tray: the canvas is the whole page, taller than the
        // window in landscape, and 0.5 of it was below the screen.
        let window = app.windows.firstMatch
        func dragOnScreen(_ x0: CGFloat, _ y: CGFloat, _ x1: CGFloat) {
            window.coordinate(withNormalizedOffset: CGVector(dx: x0, dy: y))
                .press(forDuration: 0.1, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: x1, dy: y)))
        }
        dragOnScreen(0.3, 0.5, 0.55)
        dragOnScreen(0.3, 0.62, 0.5)
        sleep(1)
        let tapeButton = app.buttons["editor.tape"].firstMatch
        XCTAssertTrue(tapeButton.waitForExistence(timeout: 5), "Tape not in the title bar")
        tapeButton.tap()
        let make = app.buttons["tape.make"].firstMatch
        XCTAssertTrue(make.waitForExistence(timeout: 5), "tape card not shown")
        make.tap()
        let studyNow = app.buttons["tape.studyNow"].firstMatch
        XCTAssertTrue(studyNow.waitForExistence(timeout: 5), "no Study them now")
        sleep(1)
        shot("tape-made", app)
        studyNow.tap()
        let flip = app.buttons["study.flip"].firstMatch
        XCTAssertTrue(flip.waitForExistence(timeout: 10), "the session of the tape's cards did not start")
        sleep(1)
        shot("tape-session", app)
        // Only tape cards are in it (siblings may wait for another day), not
        // the card quick mode made.
        var rated = 0
        let done = app.buttons["study.done"].firstMatch
        for _ in 0..<6 where !done.exists {
            guard flip.waitForExistence(timeout: 5) else { continue }
            XCTAssertTrue(app.staticTexts["study.occlusionQuestion"].firstMatch.exists, "a card that is not the tape's")
            flip.tap()
            let easy = app.buttons["study.rate.4"].firstMatch
            if easy.waitForExistence(timeout: 3) {
                easy.tap()
                rated += 1
            }
        }
        XCTAssertTrue(done.waitForExistence(timeout: 10), "summary not shown")
        XCTAssertTrue((1...2).contains(rated), "the session held \(rated) cards for 2 strips")
    }

    @MainActor
    private func shot(_ name: String, _ app: XCUIApplication) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let outputDir else { return }
        let file = english ? name : "\(language)-\(name)"
        try? shot.pngRepresentation.write(to: outputDir.appendingPathComponent("\(file).png"))
    }
}
