// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// ORG-20: the actions reach the open library; the core's tests cover its rules.
final class AssistantTests: XCTestCase {
    func testDueDatesAreDays() {
        var parts = DateComponents()
        parts.year = 2026
        parts.month = 12
        parts.day = 1
        parts.hour = 9
        let date = Calendar(identifier: .gregorian).date(from: parts)
        XCTAssertEqual(AssistantLibrary.day(date), "2026-12-01")
        XCTAssertNil(AssistantLibrary.day(nil))
    }

    func testAddingToANoteWhileLocked() throws {
        let library = StubLibraryBackend.shared
        let path = try library.assistantNewNote(text: "First.")
        XCTAssertThrowsError(try library.assistantAddToNote(path, text: "x", appLocked: true, capturesWhileLocked: false))
        try library.assistantAddToNote(path, text: "Second.", appLocked: false, capturesWhileLocked: false)
        XCTAssertEqual(try library.openNote(path).text(), "First.\n\nSecond.")
    }
}

/// ORG-20: requests from Siri and Shortcuts wait until the app takes them.
final class AssistantRequestTests: XCTestCase {
    @MainActor
    func testARequestIsTakenOnce() {
        AssistantRequests.keep(.record)
        XCTAssertEqual(AssistantRequests.take(), .record)
        XCTAssertNil(AssistantRequests.take())
        AssistantRequests.post(.open("Biology/Cells.md"))
        XCTAssertEqual(AssistantRequests.take(), .open("Biology/Cells.md"))
    }
}
