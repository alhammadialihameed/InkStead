// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Recording with the Lumen look (`-lumen.voice`, Debug builds): the same recording controls with the same
/// identifiers. The card (iPad) or the bar (iPhone) shows Mark moment, Pause and Stop, and Stop ends the recording.
final class LumenVoiceUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testRecordingsOpenTheSourceNotebook() throws {
        let app = try record()
        app.buttons["editor.back"].firstMatch.tap()
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            SidebarList.row(app, "sidebar.voiceNotes").tap()
        } else {
            PhoneTabs.tab(app, 4).tap()
        }
        let recordings = app.buttons["voice.recordings"].firstMatch
        XCTAssertTrue(recordings.waitForExistence(timeout: 10))
        recordings.tap()
        let row = app.descendants(matching: .any)["voice.recording"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        XCTAssertTrue(app.descendants(matching: .any)["voice.skipped"].firstMatch.exists)
        let env = ProcessInfo.processInfo.environment
        if let dir = env["SCREENSHOT_DIR"], !dir.isEmpty {
            let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
            let theme = env["SCREENSHOT_THEME"] ?? "light"
            let language = env["SCREENSHOT_LANGUAGE"] ?? "en"
            let file = URL(fileURLWithPath: dir).appendingPathComponent("\(device)-\(theme)-\(language)-voice-recordings.png")
            try app.screenshot().pngRepresentation.write(to: file)
        }
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["audio.player"].firstMatch.waitForExistence(timeout: 10))
    }

    @MainActor
    func testTheLumenRecordingControlsWorkAsBefore() throws {
        _ = try record()
    }

    @MainActor
    func testRecordingWithoutInterpolation() throws {
        _ = try record(eink: true)
    }

    @MainActor
    private func record(eink: Bool = false) throws -> XCUIApplication {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        if eink { app.launchArguments += ["-ui.eink", "YES"] }
        app.launchArguments += ["-pen.fingerDrawing", "always", "-audio.noticeShown", "YES"]
        addUIInterruptionMonitor(withDescription: "Microphone") { alert in
            let buttons = alert.buttons
            guard buttons.count > 0 else { return false }
            buttons.element(boundBy: buttons.count - 1).tap()
            return true
        }
        let env = ProcessInfo.processInfo.environment
        let theme = env["SCREENSHOT_THEME"] ?? "light"
        let language = env["SCREENSHOT_LANGUAGE"] ?? "en"
        app.launchArguments += UITestLaunch.fresh(language: language) + ["-lumen.voice", "-ui.theme", theme]
        UITestLaunch.silenceLogs(app)
        app.launch()

        if !PhoneLibrary.usesTabletShell(app) {
            let library = app.buttons["workspace.library"]
            if library.waitForExistence(timeout: 3) { library.tap() }
            PhoneTabs.tab(app, "Notes").tap()
            let allNotes = app.buttons["notes.allNotes"].firstMatch
            XCTAssertTrue(allNotes.waitForExistence(timeout: 5), "All notes row not found")
            allNotes.tap()
        }
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        notebook.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 10), "canvas not shown")

        if !isPad { app.buttons["editor.more"].firstMatch.tap() }
        app.buttons["editor.record"].firstMatch.tap()
        let capsule = app.buttons["audio.capsule"].firstMatch
        if !capsule.waitForExistence(timeout: 3) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(capsule.waitForExistence(timeout: 10), "recording did not start")

        if !isPad {
            let title = app.staticTexts["editor.title"].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertGreaterThan(title.frame.minY, capsule.frame.midY)
        }
        if let dir = env["SCREENSHOT_DIR"], !dir.isEmpty {
            let device = isPad ? "ipad" : "iphone"
            let file = URL(fileURLWithPath: dir).appendingPathComponent("\(device)-\(theme)-\(language)-voice\(eink ? "-eink" : "").png")
            try app.screenshot().pngRepresentation.write(to: file)
        }

        if isPad {
            capsule.tap()
            XCTAssertTrue(app.buttons["audio.mark"].firstMatch.waitForExistence(timeout: 5), "recording card not shown")
            XCTAssertTrue(app.buttons["audio.pause"].firstMatch.exists, "no Pause in the card")
            app.buttons["audio.stop"].firstMatch.tap()
        } else {
            let stop = app.buttons["audio.bar.stop"].firstMatch
            if stop.waitForExistence(timeout: 5) {
                XCTAssertTrue(app.buttons["audio.bar.mark"].firstMatch.exists, "no Mark moment in the bar")
                stop.tap()
            } else {
                capsule.tap()
                XCTAssertTrue(app.buttons["audio.stop"].firstMatch.waitForExistence(timeout: 5), "no Stop")
                app.buttons["audio.stop"].firstMatch.tap()
            }
        }
        XCTAssertTrue(capsule.waitForNonExistence(timeout: 10), "the recording did not stop")
        return app
    }
}
