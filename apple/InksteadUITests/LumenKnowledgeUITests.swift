// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Knowledge in the Lumen design (`-lumen.all`, Debug builds): a new note's graph opens as before, now on the Lumen
/// card with its centre and the legend.
final class LumenKnowledgeUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testTagsShot() throws {
        let app = XCUIApplication()
        let env = ProcessInfo.processInfo.environment
        let language = env["SCREENSHOT_LANGUAGE"] ?? "en"
        let theme = env["SCREENSHOT_THEME"] ?? "light"
        app.launchArguments += UITestLaunch.fresh(language: language) + ["-demo.seed", "-lumen.knowledge", "-ui.theme", theme]
        UITestLaunch.silenceLogs(app)
        app.launch()
        let tablet = PhoneLibrary.usesTabletShell(app)
        if tablet { LibraryTestSteps.showSidebar(app) } else { PhoneLibrary.showNotes(app) }
        let tags = app.descendants(matching: .any)[tablet ? "sidebar.tags" : "notes.tags"].firstMatch
        XCTAssertTrue(tags.waitForExistence(timeout: 10))
        tags.tap()
        XCTAssertTrue(app.staticTexts["tags.nestedHint"].firstMatch.waitForExistence(timeout: 10))
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = env["SCREENSHOT_DIR"], !dir.isEmpty {
            let output = URL(fileURLWithPath: dir, isDirectory: true)
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            let device = tablet ? "ipad" : "iphone"
            try shot.pngRepresentation.write(to: output.appendingPathComponent("\(device)-\(theme)-\(language)-tags.png"))
        }
    }

    @MainActor
    func testTheGraphOpensInTheLumenLook() {
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh() + ["-lumen.all"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneLibrary.showNotes(app)
            app.buttons["notes.allNotes"].firstMatch.tap()
        }
        let new = app.descendants(matching: .any).matching(identifier: "library.new").firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 15), "New menu not found")
        new.tap()
        app.buttons["new.note"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["markdown.title"].firstMatch.waitForExistence(timeout: 10),
                      "Markdown editor not shown")
        // The graph is in the editor's More menu.
        let more = app.buttons["markdown.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "no More menu")
        more.tap()
        let graphButton = app.descendants(matching: .any)["markdown.graph"].firstMatch
        XCTAssertTrue(graphButton.waitForExistence(timeout: 5), "no Graph in More")
        graphButton.tap()
        XCTAssertTrue(app.descendants(matching: .any)["graph.panel"].firstMatch.waitForExistence(timeout: 5), "no graph")
        XCTAssertTrue(app.descendants(matching: .any)["graph.center"].firstMatch.waitForExistence(timeout: 5), "no centre")
        XCTAssertTrue(app.descendants(matching: .any)["graph.legend"].firstMatch.exists, "no legend")
        XCTAssertTrue(app.descendants(matching: .any)["graph.filter"].firstMatch.exists, "no filters")
    }
}
