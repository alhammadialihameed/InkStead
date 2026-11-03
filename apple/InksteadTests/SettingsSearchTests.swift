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
}
