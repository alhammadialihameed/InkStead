// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// LRN-16: a notebook with nothing waiting is ready at once.
final class RecognizeFirstTests: XCTestCase {
    @MainActor
    func testNothingWaitingIsDoneAtOnce() async throws {
        let library = StubLibraryBackend.shared
        let book = try library.createNotebook(in: "", title: "Cards \(UUID().uuidString.prefix(6))")
        var steps: [[Int]] = []
        let read = await RecognizeFirst.run(notebookID: book.notebookID ?? "", in: library) { steps.append([$0, $1]) }
        XCTAssertEqual(read, 0)
        XCTAssertEqual(steps.last, [0, 0])
    }
}
