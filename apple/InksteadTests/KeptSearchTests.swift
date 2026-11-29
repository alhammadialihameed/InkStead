// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Flow 5 kept rows: the search filters in the core's syntax, the Date filter, voice notes search and the quick
/// switcher's commands.
@MainActor
final class KeptSearchTests: XCTestCase {
    func testFoldersTagsAndTitlesGoIntoTheQuery() {
        var filters = SearchFilters()
        XCTAssertEqual(filters.apply(to: " period "), "period")
        filters.folder = "Physics/Lab notes"
        filters.tag = "lab"
        filters.titlesOnly = true
        XCTAssertEqual(filters.apply(to: "period"), "period path:\"Physics/Lab notes\" tag:#lab in:title")
        XCTAssertEqual(filters.apply(to: "  "), "", "no query, no filters")
        XCTAssertFalse(filters.isEmpty)
    }

    func testTheDateFilter() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let ms = { (date: Date) in Int64(date.timeIntervalSince1970 * 1000) }
        let lastWeek = now.addingTimeInterval(-3 * 24 * 3600)
        let lastYear = now.addingTimeInterval(-400 * 24 * 3600)
        XCTAssertTrue(SearchDateFilter.any.passes(opened: nil, modifiedMs: 0, createdMs: 0, now: now))
        XCTAssertTrue(SearchDateFilter.openedThisWeek.passes(opened: lastWeek, modifiedMs: 0, createdMs: 0, now: now))
        XCTAssertFalse(SearchDateFilter.openedThisWeek.passes(opened: nil, modifiedMs: 0, createdMs: 0, now: now))
        XCTAssertTrue(SearchDateFilter.changedThisMonth.passes(opened: nil, modifiedMs: ms(now), createdMs: 0, now: now))
        XCTAssertFalse(SearchDateFilter.createdThisMonth.passes(opened: nil, modifiedMs: ms(now), createdMs: ms(lastYear), now: now))
    }

    func testCommandsMatchTheirTitles() {
        XCTAssertEqual(SwitcherCommand.matching(""), SwitcherCommand.allCases)
        XCTAssertEqual(SwitcherCommand.matching("dark"), [.darkTheme])
        XCTAssertTrue(SwitcherCommand.matching("zzz").isEmpty)
    }
}
