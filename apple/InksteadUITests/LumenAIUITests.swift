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

    /// The summary is on its card with the AI mark.
    @MainActor
    func testTheSummaryCarriesTheAIMark() throws {
        let app = LumenAI.openFixtures(lumen: true, screen: "summary")
        let card = app.descendants(matching: .any)["ai.made"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "the summary is not on its card")
        XCTAssertTrue(card.descendants(matching: .any)["ai.mark"].firstMatch.exists, "the summary is not marked AI")
    }

    /// A note's view is on its card with the AI mark and where it was made.
    @MainActor
    func testAViewCarriesTheAIMarkAndWhereItWasMade() throws {
        let app = LumenAI.openFixtures(lumen: true, screen: "views")
        let card = app.descendants(matching: .any)["ai.made"].firstMatch
        XCTAssertTrue(card.descendants(matching: .any)["ai.mark"].firstMatch.exists, "the view is not marked AI")
        XCTAssertTrue(app.staticTexts["ai.made.caption"].firstMatch.label.hasPrefix("Made on this device"))
    }

    /// The sheet that asks before sending keeps its words, its choices and their order; Cancel is as wide as Send,
    /// and taking a passage out still changes what is sent.
    @MainActor
    func testTheSendSheetKeepsItsChoicesAndCancelIsAsWideAsSend() throws {
        let app = LumenAI.openFixtures(lumen: true, screen: "send")
        let cancel = app.buttons["ai.consent.cancel"].firstMatch
        let send = app.buttons["ai.consent.send"].firstMatch
        XCTAssertTrue(cancel.exists, "no Cancel")
        XCTAssertEqual(cancel.label, "Cancel")
        XCTAssertEqual(send.label, "Send")
        XCTAssertLessThan(cancel.frame.minX, send.frame.minX, "the choices changed order")
        XCTAssertEqual(cancel.frame.width, send.frame.width, accuracy: 1, "Cancel is not as wide as Send")
        XCTAssertEqual(cancel.frame.height, send.frame.height, accuracy: 1)
        XCTAssertTrue(app.navigationBars.staticTexts["Send to your engine?"].firstMatch.exists, "the title changed")
        let tokens = app.descendants(matching: .any)["ai.consent.tokens"].firstMatch
        XCTAssertEqual(tokens.label, "About 26 tokens")
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Pendulum")).firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label == %@", "ai.consent.tokens", "About 12 tokens"))
            .firstMatch.waitForExistence(timeout: 3), "taking a passage out did not change what is sent: \(tokens.label)")
    }

    /// With the flag off the sheet is as before: Cancel at its own width, apart from Send.
    @MainActor
    func testTheSendSheetIsAsBeforeWithTheFlagOff() throws {
        let app = LumenAI.openFixtures(lumen: false, screen: "send")
        let cancel = app.buttons["ai.consent.cancel"].firstMatch
        let send = app.buttons["ai.consent.send"].firstMatch
        XCTAssertGreaterThan(send.frame.minX - cancel.frame.maxX, 40, "the buttons moved together with the flag off")
        XCTAssertFalse(app.descendants(matching: .any)["ai.mark"].firstMatch.exists)
    }
}

enum LumenAI {
    /// - Parameter screen: nil for Ask; "summary", "send" or "views" for that sheet's fixture.
    @MainActor
    static func openFixtures(lumen: Bool, screen: String? = nil, language: String = "en", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        let fixture = screen.map { "-lumen.ai.fixtures.\($0)" } ?? "-lumen.ai.fixtures"
        app.launchArguments += [fixture, "-lumen.fresh"] + (lumen ? ["-lumen.ai"] : []) + extra + UITestLaunch.fresh(language: language)
        UITestLaunch.silenceLogs(app)
        app.launch()
        let first = switch screen {
        case "send": "ai.consent.send"
        case "views": "ai.made"
        default: "ai.engine"
        }
        XCTAssertTrue(app.descendants(matching: .any)[first].firstMatch.waitForExistence(timeout: 15), "the fixtures did not open")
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
        try capture(nil, name: "ask")
    }

    @MainActor
    func testCaptureSheets() throws {
        for screen in ["summary", "send", "views"] { try capture(screen, name: screen) }
    }

    @MainActor
    private func capture(_ screen: String?, name: String) throws {
        let app = LumenAI.openFixtures(lumen: true, screen: screen, language: language, extra: ["-ui.theme", theme])
        Thread.sleep(forTimeInterval: 1.5)
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let file = outputDir.appendingPathComponent("\(device)-\(theme)-\(language)-ai-\(name).png")
        try app.screenshot().pngRepresentation.write(to: file)
        app.terminate()
    }
}
