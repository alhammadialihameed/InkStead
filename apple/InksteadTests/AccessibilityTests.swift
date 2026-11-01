// SPDX-License-Identifier: GPL-3.0-or-later

@testable import Inkstead
import XCTest

/// The page description and when VoiceOver hears about saving and sync
/// (UI-20, design/accessibility.md).
final class AccessibilityTests: XCTestCase {
    func testPageLabelHasTheNumberAndTheCount() {
        let label = PageDescription.label(number: 2, count: 5)
        XCTAssertTrue(label.contains("2") && label.contains("5"), label)
        XCTAssertFalse(PageDescription.label(number: 1, count: 1).contains("1 "), "one page has no count")
    }

    func testValueStartsWithTheStrokeCountAndAddsTheHandwriting() {
        let value = PageDescription.value(strokes: 12, recognized: "Shopping list\nmilk")
        XCTAssertTrue(value.hasPrefix("12 "), value)
        XCTAssertTrue(value.contains("Shopping list. milk"), value)
        // Nothing recognized, or not current: only the count.
        XCTAssertEqual(PageDescription.value(strokes: 3, recognized: nil), PageDescription.value(strokes: 3, recognized: "  \n"))
        // An empty page says so, whatever an old text file says.
        XCTAssertEqual(PageDescription.value(strokes: 0, recognized: "old"), PageDescription.value(strokes: 0, recognized: nil))
    }

    func testLongHandwritingIsCutAtAWord() {
        let text = Array(repeating: "word", count: 400).joined(separator: " ")
        let spoken = PageDescription.spoken(text, limit: 50)
        XCTAssertLessThanOrEqual(spoken.count, 51)
        XCTAssertTrue(spoken.hasSuffix("word…"), spoken)
    }

    func testSavedIsSaidAtMostOnceAMinute() {
        let now = Date()
        XCTAssertTrue(AnnouncementPolicy.announcesSaved(last: nil, now: now))
        XCTAssertFalse(AnnouncementPolicy.announcesSaved(last: now.addingTimeInterval(-10), now: now))
        XCTAssertTrue(AnnouncementPolicy.announcesSaved(last: now.addingTimeInterval(-61), now: now))
    }

    func testSyncSaysTroubleAndItsEndOnly() {
        // Every edit goes through Syncing: not news.
        XCTAssertNil(AnnouncementPolicy.sync(lastSpoken: nil, now: .sending(2)))
        XCTAssertNil(AnnouncementPolicy.sync(lastSpoken: nil, now: .upToDate))
        XCTAssertNil(AnnouncementPolicy.sync(lastSpoken: nil, now: .connecting))
        // Going offline is, once.
        XCTAssertNotNil(AnnouncementPolicy.sync(lastSpoken: nil, now: .offline(0)))
        XCTAssertNil(AnnouncementPolicy.sync(lastSpoken: .offline(0), now: .offline(3)))
        // Back up to date after trouble is.
        XCTAssertNotNil(AnnouncementPolicy.sync(lastSpoken: .offline(1), now: .upToDate))
        XCTAssertNotNil(AnnouncementPolicy.sync(lastSpoken: .attention("x"), now: .upToDate))
        // A new problem is; the same one again is not.
        XCTAssertNotNil(AnnouncementPolicy.sync(lastSpoken: .upToDate, now: .attention("Server full")))
        XCTAssertNil(AnnouncementPolicy.sync(lastSpoken: .attention("Server full"), now: .attention("Server full")))
        XCTAssertTrue(AnnouncementPolicy.sync(lastSpoken: nil, now: .attention("Server full"))?.contains("Server full") == true)
    }

    func testHeadingRotorMovesFromHeadingToHeading() {
        let headings = [NSRange(location: 0, length: 7), NSRange(location: 40, length: 9), NSRange(location: 90, length: 5)]
        XCTAssertEqual(RotorSearch.next(after: nil, forward: true, in: headings)?.location, 0)
        XCTAssertEqual(RotorSearch.next(after: nil, forward: false, in: headings)?.location, 90)
        XCTAssertEqual(RotorSearch.next(after: 0, forward: true, in: headings)?.location, 40)
        XCTAssertEqual(RotorSearch.next(after: 40, forward: false, in: headings)?.location, 0)
        XCTAssertNil(RotorSearch.next(after: 90, forward: true, in: headings))
        XCTAssertNil(RotorSearch.next(after: nil, forward: true, in: []))
    }
}
