// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// Knowledge as one place under its Lumen flag: the dot calendar's month (blanks before the first day in the week the
/// calendar starts, its days, its neighbours), which columns read as a rating, the tabs, the pieces build, and the new
/// words are in English, Dutch and Arabic.
@MainActor
final class LumenKnowledgePlaceTests: XCTestCase {
    private func calendar(firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    func testAMonthStartsOnItsWeekdayInTheCalendarsWeek() throws {
        // 1 December 2026 is a Tuesday.
        let monday = try XCTUnwrap(LumenMonth(key: "2026-12", calendar: calendar(firstWeekday: 2)))
        XCTAssertEqual(monday.leadingBlanks, 1)
        XCTAssertEqual(monday.days, 31)
        let sunday = try XCTUnwrap(LumenMonth(key: "2026-12", calendar: calendar(firstWeekday: 1)))
        XCTAssertEqual(sunday.leadingBlanks, 2)
        XCTAssertEqual(LumenMonth(key: "2027-02", calendar: calendar(firstWeekday: 2))?.days, 28)
        XCTAssertNil(LumenMonth(key: "2026-13", calendar: calendar(firstWeekday: 2)))
        XCTAssertNil(LumenMonth(key: "december", calendar: calendar(firstWeekday: 2)))
    }

    func testDaysAndNeighboursAreTheCoresKeys() throws {
        let cal = calendar(firstWeekday: 2)
        let month = try XCTUnwrap(LumenMonth(key: "2026-12", calendar: cal))
        XCTAssertEqual(month.day(9), "2026-12-09")
        XCTAssertEqual(month.adding(months: 1, calendar: cal), "2027-01")
        XCTAssertEqual(month.adding(months: -12, calendar: cal), "2025-12")
        XCTAssertEqual(LumenMonth.key(of: "2026-12-09"), "2026-12")
        XCTAssertEqual(LumenMonth.weekdays(calendar: cal).count, 7)
    }

    func testOnlyARatingColumnOfWholeNumbersUpToFiveIsStars() {
        XCTAssertTrue(LumenRating.isRating(key: "rating", values: ["4", "5", "", "0"]))
        XCTAssertTrue(LumenRating.isRating(key: "note.rating", values: ["3"]))
        XCTAssertFalse(LumenRating.isRating(key: "rating", values: ["4.5", "3"]), "not whole numbers")
        XCTAssertFalse(LumenRating.isRating(key: "rating", values: ["7"]), "past five")
        XCTAssertFalse(LumenRating.isRating(key: "rating", values: ["", ""]), "nothing filled in")
        XCTAssertFalse(LumenRating.isRating(key: "year", values: ["2012", "2016"]), "another number")
        XCTAssertEqual(LumenRating.stars("4"), 4)
        XCTAssertEqual(LumenRating.stars(""), 0)
        XCTAssertNil(LumenRating.stars("six"))
    }

    func testTheTabsAndPiecesAreThere() {
        XCTAssertEqual(LumenKnowledgeTab.allCases, [.graph, .daily, .bases])
        for tab in LumenKnowledgeTab.allCases { XCTAssertFalse(tab.title.isEmpty) }
        XCTAssertEqual(LumenKnowledge.place, "lumen.knowledge")
        let host = UIHostingController(rootView: LumenRatingStars(value: 4).inkThemed())
        host.view.frame = CGRect(x: 0, y: 0, width: 200, height: 40)
        host.view.layoutIfNeeded()
        XCTAssertGreaterThan(host.sizeThatFits(in: CGSize(width: 200, height: CGFloat.infinity)).width, 0)
    }

    func testTheNewWordsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Knowledge/LumenKnowledge.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        for key in ["Graph", "Daily notes", "Databases", "Today’s note", "Create today’s note", "Open today’s note",
                    "Centre of the graph", "Has a daily note", "Around %@", "%@ of 5 stars", "Explore"] {
            let entry = try XCTUnwrap(strings[key], key)
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
    }
}
