// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// AI in Lumen (`LumenFlags.ai`): off by default, on with `-lumen.all`, and presentation only: the Lumen files reach
/// no AI service, model, engine, prompt, consent, network, key or Keychain API; the fixtures hold invented text only.
@MainActor
final class LumenAITests: XCTestCase {
    func testTheAIFlagIsOffByDefaultAndOnWithAll() {
        let suite = UserDefaults(suiteName: "LumenAITests")!
        suite.removePersistentDomain(forName: "LumenAITests")
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [:], allOn: false, launched: []).ai)
        XCTAssertTrue(LumenFlags(defaults: suite, savedValues: [:], allOn: true, launched: []).ai)
        XCTAssertEqual(LumenArea.ai.key, "lumen.ai")
        XCTAssertEqual(LumenFlags.argument(for: .ai), "-lumen.ai")
    }

    func testTheLumenFilesOnlyDraw() throws {
        let apple = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        for file in ["Inkstead/Lumen/AI/LumenAI.swift", "Inkstead/Lumen/AI/LumenAIFixtures.swift"] {
            let text = try String(contentsOf: apple.appendingPathComponent(file), encoding: .utf8)
            for call in ["AIService", "service.", "libraryAI", "AIAskModel", "AISummaryModel", "AIKeyStore", "Keychain",
                         "URLSession", "URLRequest", "http", "prompt", "approve(", "consent", "download", "apiKey",
                         "LocalModel", "AIModels"] {
                XCTAssertFalse(text.contains(call), "\(file) reaches \(call)")
            }
        }
    }

    /// The fixture screen is a Debug-only switch: Release builds never read it.
    func testTheFixturesAreBehindADebugSwitch() throws {
        let apple = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: apple.appendingPathComponent("Inkstead/Lumen/AI/LumenAIFixtures.swift"), encoding: .utf8)
        XCTAssertTrue(text.contains("TestSwitches.has(\"-lumen.ai.fixtures\")"))
        XCTAssertTrue(text.contains("#if DEBUG"))
    }

    func testItsStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/AI/LumenAI.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
    }
}
