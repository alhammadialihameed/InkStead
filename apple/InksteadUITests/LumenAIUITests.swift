// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// AI in Lumen (`-lumen.ai`, Debug builds) on the Ask layout with invented text (`-lumen.ai.fixtures`, no engine and
/// no key): every answer carries the AI mark, and with the flag off nothing of the Lumen look shows.
final class LumenAIUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testEveryAnswerCarriesTheAIMark() throws {
        let app = LumenAI.openFixtures(lumen: true)
        let marks = app.descendants(matching: .any).matching(identifier: "ai.mark")
        // One in the engine's badge, one on each of the two answers.
        XCTAssertTrue(marks.element(boundBy: 2).waitForExistence(timeout: 5), "not every answer is marked AI: \(marks.count)")
        XCTAssertEqual(marks.firstMatch.label, "Made with AI")
        XCTAssertTrue(app.descendants(matching: .any)["ai.engine"].firstMatch.exists, "no engine badge")
        XCTAssertTrue(app.staticTexts["Sources"].firstMatch.exists, "no sources under the answer")
    }

    @MainActor
    func testWithTheFlagOffTheAskLayoutIsAsBefore() throws {
        let app = LumenAI.openFixtures(lumen: false)
        XCTAssertTrue(app.descendants(matching: .any)["ai.engine"].firstMatch.waitForExistence(timeout: 10), "no engine badge")
        XCTAssertFalse(app.descendants(matching: .any)["ai.mark"].firstMatch.exists, "the Lumen AI mark shows with the flag off")
    }
}

enum LumenAI {
    @MainActor
    static func openFixtures(lumen: Bool, language: String = "en", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-lumen.ai.fixtures"] + (lumen ? ["-lumen.ai"] : []) + extra + UITestLaunch.fresh(language: language)
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["ai.engine"].firstMatch.waitForExistence(timeout: 15), "the fixtures did not open")
        return app
    }
}

/// Review pictures of AI in Lumen on the invented Ask fixtures. Runs only when SCREENSHOT_DIR is set; SCREENSHOT_THEME
/// and SCREENSHOT_LANGUAGE choose the look and name the files.
final class LumenAIShotsUITests: XCTestCase {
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
        MainActor.assumeIsolated {
            for turn in [UIDeviceOrientation.landscapeRight, .landscapeLeft, .portrait] {
                XCUIDevice.shared.orientation = turn
                Thread.sleep(forTimeInterval: 0.4)
            }
        }
    }

    @MainActor
    func testCaptureAsk() throws {
        let app = LumenAI.openFixtures(lumen: true, language: language, extra: ["-ui.theme", theme])
        Thread.sleep(forTimeInterval: 1.5)
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let file = outputDir.appendingPathComponent("\(device)-\(theme)-\(language)-ai-ask.png")
        try app.screenshot().pngRepresentation.write(to: file)
    }
}
