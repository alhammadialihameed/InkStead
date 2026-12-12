// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

#if canImport(InksteadCore)
@MainActor
final class LumenTodayPersistenceTests: XCTestCase {
    private func fixture() throws -> (LibraryBackend, TaskEntry) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        let library = try CoreBridge.openLibrary(path: directory.path(percentEncoded: false))
        let entry = try library.createNotebook(in: "", title: "Work")
        let book = try library.openNotebook(id: XCTUnwrap(entry.notebookID))
        let page = try book.openPage(id: XCTUnwrap(book.pages().first?.id))
        let canvas = try XCTUnwrap(page as? CanvasPageBackend)
        _ = try canvas.addObject(json: InkObject.json(type: "checkbox", rect: CGRect(x: 40, y: 80, width: 18, height: 18),
            extra: ["checked": false, "label": [String](), "task": ["due": DayString.today]]))
        try page.save()
        let task = try XCTUnwrap(library.knowledge?.tasks(TaskQuery()).first { $0.path == entry.path })
        XCTAssertEqual(task.due, DayString.today)
        return (library, task)
    }

    private func checked(_ task: TaskEntry, in library: LibraryBackend) throws -> Bool {
        let book = try library.openNotebook(id: XCTUnwrap(library.item(task.path).notebookID))
        let page = try book.openPage(id: XCTUnwrap(task.pageID))
        let canvas = try XCTUnwrap(page as? CanvasPageBackend)
        return try XCTUnwrap(canvas.objects().first { $0.id == task.objectID }?.bool("checked"))
    }

    func testRepeatedTickAndUndoReadTheReopenedCheckbox() throws {
        let (library, task) = try fixture()
        try NotebookTasks.setDone(task, true, library: library)
        try NotebookTasks.setDone(task, true, library: library)
        XCTAssertTrue(try checked(task, in: library))
        try NotebookTasks.setDone(task, false, library: library)
        XCTAssertFalse(try checked(task, in: library))
    }
}
#endif
