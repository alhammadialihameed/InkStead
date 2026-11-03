// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Settings search (UI-03 item 3).
@MainActor
final class SettingsSearchTests: XCTestCase {
    func testSearchNeedsEveryWord() {
        XCTAssertTrue(SettingsSearch.matches("dark", "Theme Appearance dark, light, night"))
        XCTAssertTrue(SettingsSearch.matches("  NIGHT them ", "Theme Appearance dark, light, night"))
        XCTAssertFalse(SettingsSearch.matches("dark sync", "Theme Appearance dark, light, night"))
        XCTAssertFalse(SettingsSearch.matches("   ", "Theme"))
        XCTAssertTrue(SettingsSearch.matches("theme", "Thème"))
    }

    func testSearchFindsThemeByASynonymAndShowsANameOnce() {
        let entries = [
            SettingsEntry(title: "Theme", place: "Appearance", synonyms: "dark, night", target: .row("settings.theme")),
            SettingsEntry(title: "Language", place: "General", synonyms: "", target: .row("settings.language")),
            SettingsEntry(title: "Theme", place: "Other", synonyms: "dark", target: .page(.about)),
        ]
        XCTAssertEqual(SettingsSearch.results("dark", in: entries).map(\.title), ["Theme"])
        XCTAssertTrue(SettingsSearch.results("pen", in: entries).isEmpty)
    }

    func testTheIndexHasAPlaceForEverySettingsPage() {
        let pages = SettingsSearch.index.compactMap { entry -> SettingsPage? in
            if case .page(let page) = entry.target { return page }
            return nil
        }
        for page: SettingsPage in [.sync, .location, .eyeComfort, .toolbar, .canvas, .audio, .ai, .backup, .encryption, .appLock, .crashReports, .about] {
            XCTAssertTrue(pages.contains(page), "\(page)")
        }
    }

    func testHitsPutNamesFirstMarkTheMatchAndNameTheOtherWord() {
        let entries = [
            SettingsEntry(title: "Theme", place: "Appearance", synonyms: "dark, night", target: .row("settings.theme")),
            SettingsEntry(title: "Pages in dark theme", place: "Appearance", synonyms: "", target: .row("settings.darkPages")),
            SettingsEntry(title: "Dark mode helper", place: "Other", synonyms: "", target: .page(.about)),
        ]
        let hits = SettingsSearch.hits("dark", in: entries)
        XCTAssertEqual(hits.map(\.entry.title), ["Dark mode helper", "Pages in dark theme", "Theme"])
        let middle = hits[1]
        XCTAssertEqual(middle.mark.map { String(middle.entry.title[$0]) }, "dark")
        XCTAssertNil(middle.synonym)
        XCTAssertNil(hits[2].mark)
        XCTAssertEqual(hits[2].synonym, "dark")
    }

    func testHitsStopAtEight() {
        let entries = (1...12).map {
            SettingsEntry(title: "Pen \($0)", place: "Pen", synonyms: "", target: .page(.canvas))
        }
        XCTAssertEqual(SettingsSearch.hits("pen", in: entries).count, SettingsSearch.maxHits)
    }
}
