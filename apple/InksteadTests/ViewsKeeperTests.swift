// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// AUD-23: views update once a note has been quiet for a minute.
final class ViewsKeeperTests: XCTestCase {
    func testOnlyQuietNotesAreDue() {
        var s = ViewsSchedule()
        let t0 = Date(timeIntervalSince1970: 1_000)
        s.noteChanged("Biology/Cells.md", at: t0)
        s.noteChanged("Biology/Cells.views/Key points.md", at: t0)
        s.noteChanged("Lab.ink", at: t0.addingTimeInterval(30))
        s.noteChanged("photo.png", at: t0)
        XCTAssertTrue(s.due(at: t0.addingTimeInterval(59)).isEmpty)
        let due = s.due(at: t0.addingTimeInterval(61))
        XCTAssertEqual(due.map(\.path), ["Biology/Cells.md"])
        XCTAssertEqual(due.first?.quietMs, 61_000)
        // A change restarts the wait.
        s.noteChanged("Lab.ink", at: t0.addingTimeInterval(80))
        XCTAssertTrue(s.due(at: t0.addingTimeInterval(100)).isEmpty)
        XCTAssertEqual(s.due(at: t0.addingTimeInterval(141)).map(\.path), ["Lab.ink"])
        XCTAssertTrue(s.changed.isEmpty)
    }
}
