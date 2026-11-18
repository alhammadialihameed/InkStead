// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Replay strokes (#278, flow 2 `e2-replay`): written order from the ids' ULID time, pauses kept
/// short, the dot along the stroke being written.
final class StrokeReplayTests: XCTestCase {
    private func stroke(_ id: String, from x: Float) -> InkStroke {
        // An outline that goes along y = 0 and back along y = 2.
        let outline: [Float] = [x, 0, x + 100, 0, x + 100, 2, x, 2]
        return InkStroke(id: id, style: InkStyle(tool: .ballpoint, color: "#000000FF", width: 2),
                         bbox: CGRect(x: CGFloat(x), y: 0, width: 100, height: 2), outline: outline, opacity: 1)
    }

    func testReadsTheTimeOfAULID() {
        XCTAssertEqual(StrokeReplayTimeline.writtenMs("s-01ARZ3NDEKTSV4RRFFQ69G5FAV"), 1_469_922_850_259)
        XCTAssertNil(StrokeReplayTimeline.writtenMs("s-1"))
        XCTAssertNil(StrokeReplayTimeline.writtenMs("l-main"))
    }

    func testPlaysInWrittenOrderWithShortPauses() {
        // The second stroke was written 10 s after the first, but comes first on the page.
        let later = stroke("s-01ARZ3NDEKTSV4RRFFQ69G5FAV".replacingOccurrences(of: "01ARZ3NDEK", with: "01ARZ3NQ73"), from: 200)
        let first = stroke("s-01ARZ3NDEKTSV4RRFFQ69G5FAV", from: 0)
        let timeline = StrokeReplayTimeline(strokes: [later, first])
        XCTAssertEqual(timeline.items.map(\.id), [first.id, later.id])
        XCTAssertEqual(timeline.items[1].start - timeline.items[0].end, StrokeReplayTimeline.longestPause, accuracy: 1e-9)
        XCTAssertEqual(timeline.shown(at: 0), [first.id])
        XCTAssertEqual(timeline.shown(at: timeline.total), [first.id, later.id])
    }

    func testTheDotRidesAlongTheStroke() throws {
        let timeline = StrokeReplayTimeline(strokes: [stroke("s-01ARZ3NDEKTSV4RRFFQ69G5FAV", from: 0)])
        let item = try XCTUnwrap(timeline.items.first)
        XCTAssertEqual(timeline.dot(at: item.start)?.x, 0)
        XCTAssertEqual(timeline.dot(at: item.end)?.x, 100)
        XCTAssertNil(StrokeReplayTimeline(strokes: []).dot(at: 1))
    }
}
