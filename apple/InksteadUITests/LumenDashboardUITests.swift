// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

@MainActor
final class LumenDashboardUITests: XCTestCase {
    private var pad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    func testLibraryTodayAndVoice() throws { try check(theme: "light", language: "en") }
    func testDarkDashboard() throws { try check(theme: "dark", language: "en") }
    func testArabicDashboard() throws { try check(theme: "light", language: "ar") }
    func testEmptyDashboard() throws { try check(theme: "light", language: "en", empty: true) }

    private func check(theme: String, language: String, empty: Bool = false) throws {
        continueAfterFailure = false
        if pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        var arguments = UITestLaunch.fresh(language: language) + ["-lumen.all", "-lumen.extraPlaces", "-ui.theme", theme]
        if !empty {
            arguments += ["-demo.seed", "-demo.today", "-demo.dashboard"]
            let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let tone = root.appendingPathComponent("core/crates/inkstead-core/tests/fixtures/tone.aac")
            app.launchEnvironment["DASHBOARD_TONE"] = try Data(contentsOf: tone).base64EncodedString()
        }
        UITestLaunch.silenceLogs(app)
        app.launchArguments = arguments
        app.launch()

        func element(_ id: String) -> XCUIElement {
            let item = app.descendants(matching: .any)[id].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 30), id)
            return item
        }
        func shot(_ area: String, state: String? = nil) {
            func capture(_ device: String) {
                let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                image.name = [device, theme, language, area, state ?? (empty ? "empty" : "filled")].joined(separator: "-")
                image.lifetime = .keepAlways
                add(image)
            }
            capture(pad ? "ipad" : "iphone")
            if pad {
                XCUIDevice.shared.orientation = .portrait
                // XCTest can report portrait while the compositor is still rotating the previous frame.
                XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 5))
                Thread.sleep(forTimeInterval: 1)
                capture("ipad-portrait")
                XCUIDevice.shared.orientation = .landscapeLeft
            }
        }

        if !pad {
            PhoneLibrary.showNotes(app)
            element("notes.allNotes").tap()
        }
        if empty {
            element("library.notebook").press(forDuration: 1)
            element("item.trash").tap()
            _ = element("library.start")
            _ = app.descendants(matching: .any)["library.toast"].firstMatch.waitForNonExistence(timeout: 12)
        } else {
            let recent = element("library.showRecent")
            let folder = element("library.newFolderTile")
            XCTAssertLessThan(recent.frame.minY, folder.frame.minY)
            XCTAssertLessThan(folder.frame.minY, element("library.heading").frame.minY)
        }
        shot("Library")
        if !empty && language == "en" && theme == "light" {
            let folder = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "library.folder", "Work")).firstMatch
            XCTAssertTrue(folder.waitForExistence(timeout: 8))
            if !folder.isHittable { app.swipeUp() }
            folder.tap()
            _ = element("empty.new")
            shot("Library", state: "folder")
        }
        if pad {
            LibraryTestSteps.showSidebar(app)
            element("sidebar.today").tap()
        } else {
            PhoneTabs.tab(app, "Today").tap()
        }
        _ = element("today.calendar")
        if !empty {
            _ = element("knowledge.excerpt")
            _ = element("today.study.overview")
        }
        shot("Today")
        if pad {
            LibraryTestSteps.showSidebar(app)
            SidebarList.row(app, "sidebar.voiceNotes").tap()
        } else {
            PhoneTabs.tab(app, "Voice").tap()
        }
        _ = element("voice.recordings")
        let row = element("voice.conversation")
        if !empty { _ = element("voice.recording") }
        if !pad && empty { row.tap() }
        if pad || empty { _ = element("voice.text") }
        shot("Voice")
        if !pad && !empty {
            row.tap()
            _ = element("voice.text")
            shot("Voice", state: "thread")
            XCTAssertFalse(app.buttons["voice.back"].exists)
            let bar = app.navigationBars.firstMatch
            XCTAssertTrue(bar.buttons["voice.speechSettings"].exists)
            XCTAssertTrue(bar.staticTexts.firstMatch.exists, "no conversation title in the navigation bar")
            let rtl = language == "ar"
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: rtl ? 0.995 : 0.005, dy: 0.45))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: rtl ? 0.10 : 0.90, dy: 0.45))
            start.press(forDuration: 0.1, thenDragTo: end)
            _ = element("voice.conversation")
            _ = element("voice.recordings")
        }
    }
}
