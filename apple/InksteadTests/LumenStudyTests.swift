// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The Lumen Study place (`LumenFlags.study`): off by default, its words in three languages, and presentation only:
/// the Lumen views reach no study, schedule (FSRS) or rating API; the screen starts sessions and opens its sheets as
/// before.
@MainActor
final class LumenStudyTests: XCTestCase {
    func testTheStudyFlagIsOffByDefault() {
        let suite = UserDefaults(suiteName: "LumenStudyTests")!
        suite.removePersistentDomain(forName: "LumenStudyTests")
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [:], allOn: false, launched: []).study)
        XCTAssertEqual(LumenArea.study.key, "lumen.study")
        XCTAssertEqual(LumenFlags.argument(for: .study), "-lumen.study")
    }

    func testTheLumenViewsOnlyDraw() throws {
        let apple = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let lumen = try String(contentsOf: apple.appendingPathComponent("Inkstead/Lumen/Study/LumenStudy.swift"), encoding: .utf8)
        for call in ["library", ".study", "studyRate", "studyQueue", "studyOverview", "studyStats", "rate(", "Keychain",
                     "StudySessionRequest", "newDeck("] {
            XCTAssertFalse(lumen.contains(call), "LumenStudy.swift reaches \(call)")
        }
    }

    /// Next 7 days names today first and then six weekdays, each once.
    func testTheForecastNamesSevenDays() {
        let names = (0..<7).map(LumenStudyForecast.weekday)
        XCTAssertEqual(Set(names).count, 7, names.description)
    }

    func testItsStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Study/LumenStudy.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: [String: [String: String]]], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
            for (language, unit) in localizations {
                let value = try XCTUnwrap(unit["stringUnit"]?["value"], "\(key) \(language)")
                XCTAssertEqual(value.components(separatedBy: "%lld").count, key.components(separatedBy: "%lld").count, "\(key) \(language)")
            }
        }
    }
}
