// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// The study parts of the editor read cards off the main thread but change the page on it (the
/// #427 family: in Swift 5 mode a plain `Task` in a nonisolated method runs off main).
final class StudyThreadTests: XCTestCase {
    @MainActor
    func testCardIconsGoOnThePageOnTheMainThreadWhoeverAsks() async throws {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Cards")
        let model = try NotebookEditorModel(library: library, notebookID: item.id)
        let canvas = InkCanvasView(frame: CGRect(x: 0, y: 0, width: 800, height: 1000))
        model.attach(canvas, appearance: CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground))

        // The icons are set by a task of its own once they are read, and that task must run on main
        // (setCardMarks asserts it); a plain Task here started on the global executor.
        model.refreshPageCards()
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(model.pageCardMarks.count, 0)
    }
}
