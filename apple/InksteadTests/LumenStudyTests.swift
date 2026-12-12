// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The Lumen Study place (`LumenFlags.study`): off by default, its words in three languages, and presentation only:
/// the Lumen views reach no study, schedule (FSRS) or rating API; the screen starts sessions and opens its sheets as
/// before.
@MainActor
final class LumenStudyTests: XCTestCase {
    func testRetentionUsesReviewsInsteadOfRatings() {
        let settings = AppSettings.shared
        let saved = settings.language
        defer { settings.setLanguage(saved) }
        settings.setLanguage(.en)
        var stats = StudyStatsInfo(retentionPeriod: 74.6, ratingsPeriod: 91)
        XCTAssertEqual(LumenDeckRetention.label(stats), "No reviews in the last 7 days")
        stats.reviewsPeriod = 12
        XCTAssertEqual(LumenDeckRetention.label(stats), "7 days · Retention 75% · Reviews 12")
        stats.retentionPeriod = 0
        XCTAssertTrue(LumenDeckRetention.label(stats).contains("0%"))
    }

    func testTodayAndStudyShareTheSameEstimate() {
        XCTAssertEqual(StudyModel.minutes(waiting: 13, msPerCard: 0), 2)
        XCTAssertEqual(StudyModel.minutes(waiting: 6, msPerCard: 30_000), 3)
        XCTAssertEqual(StudyModel.minutes(waiting: 1, msPerCard: 400), 1)
    }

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
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: [String: Any]], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
            for (language, localization) in localizations {
                if let plural = (localization["variations"] as? [String: Any])?["plural"] as? [String: [String: [String: String]]] {
                    // A count's words: every language has "other" with the number in it; Arabic's zero, one and two
                    // may say the number in words.
                    XCTAssertTrue(language != "ar" || Set(plural.keys) == ["zero", "one", "two", "few", "many", "other"], "\(key) \(language)")
                    let other = try XCTUnwrap(plural["other"]?["stringUnit"]?["value"], "\(key) \(language)")
                    XCTAssertEqual(other.components(separatedBy: "%lld").count, key.components(separatedBy: "%lld").count, "\(key) \(language)")
                } else {
                    let unit = try XCTUnwrap(localization["stringUnit"] as? [String: String], "\(key) \(language)")
                    let value = try XCTUnwrap(unit["value"], "\(key) \(language)")
                    XCTAssertEqual(value.components(separatedBy: "%lld").count, key.components(separatedBy: "%lld").count, "\(key) \(language)")
                }
            }
        }
    }

    /// Review 3: a deck's counts in words, the zeros left out, then its size, with the plural each language needs.
    func testADecksCountsAreWords() {
        let settings = AppSettings.shared
        let saved = settings.language
        defer { settings.setLanguage(saved) }
        settings.setLanguage(.en)
        let deck = DeckEntry(deck: "biology", name: "biology", depth: 0, new: 4, learning: 0, due: 0, total: 5, preset: "")
        XCTAssertEqual(LumenDeckRow.counts(deck), "4 new · 5 cards")
        var one = deck
        one.new = 0; one.due = 1; one.total = 1
        XCTAssertEqual(LumenDeckRow.counts(one), "1 to review · 1 card")
        settings.setLanguage(.nl)
        XCTAssertEqual(LumenDeckRow.counts(one), "1 te herhalen · 1 kaart")
        settings.setLanguage(.ar)
        XCTAssertTrue(LumenDeckRow.counts(one).hasSuffix("بطاقة واحدة"), LumenDeckRow.counts(one))
    }
}
