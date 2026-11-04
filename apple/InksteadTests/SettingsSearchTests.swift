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
            SettingsEntry(title: "Theme", group: .appearance, synonyms: "dark, night", target: .row("settings.theme")),
            SettingsEntry(title: "Language", group: .general, synonyms: "", target: .row("settings.language")),
            SettingsEntry(title: "Theme", group: .about, synonyms: "dark", target: .group),
        ]
        XCTAssertEqual(SettingsSearch.results("dark", in: entries).map(\.title), ["Theme"])
        XCTAssertTrue(SettingsSearch.results("pen", in: entries).isEmpty)
    }

    func testTheIndexFindsEveryGroupAndEveryPage() {
        let index = SettingsSearch.index
        for group in SettingsGroup.allCases {
            XCTAssertTrue(index.contains { $0.group == group }, "\(group)")
        }
        for page: SettingsPage in [.sync, .location, .eyeComfort, .toolbar, .canvas, .audio, .ai, .backup, .encryption, .appLock, .crashReports, .about] {
            let place = page.place
            XCTAssertTrue(index.contains { entry in
                guard entry.group == place.group else { return false }
                if let push = place.push { return entry.target == .page(push) }
                return true
            }, "\(page)")
        }
    }

    func testGroupsAreInTheOrderOfTheDesign() {
        XCTAssertEqual(SettingsGroup.allCases.count, 14)
        XCTAssertEqual(SettingsGroup.allCases.first, .general)
        XCTAssertEqual(SettingsGroup.allCases.last, .about)
        XCTAssertEqual(SettingsPage.sync.place.group, .sync)
        XCTAssertNil(SettingsPage.sync.place.push)
        XCTAssertEqual(SettingsPage.appLock.place.group, .privacy)
        XCTAssertEqual(SettingsPage.appLock.place.push, .appLock)
    }

    func testHitsPutNamesFirstMarkTheMatchAndNameTheOtherWord() {
        let entries = [
            SettingsEntry(title: "Theme", group: .appearance, synonyms: "dark, night", target: .row("settings.theme")),
            SettingsEntry(title: "Pages in dark theme", group: .appearance, synonyms: "", target: .row("settings.darkPages")),
            SettingsEntry(title: "Dark mode helper", group: .about, synonyms: "", target: .group),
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
            SettingsEntry(title: "Pen \($0)", group: .pen, synonyms: "", target: .group)
        }
        XCTAssertEqual(SettingsSearch.hits("pen", in: entries).count, SettingsSearch.maxHits)
    }
}
