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

    func testWeeklyPlannerUsesTheSelectedWeekAcrossNewYear() async throws {
        let (library, _) = try fixture()
        let canvas = try XCTUnwrap(library as? CanvasLibraryBackend)
        let spec = InkPlannerSpec(title: "Study", from: "2026-12", to: "2027-01", pages: ["month", "week", "day"],
                                  weekStart: "sunday", locale: "en", hijri: false, style: "light", paper: "a4", weekLayout: "columns")
        let planner = try canvas.createPlanner(in: "", spec: spec)
        let model = LumenTodayModel()
        model.selected = try XCTUnwrap(DayString.date("2027-01-03"))
        await model.load(library)
        let target = try XCTUnwrap(model.snapshot.planner)
        XCTAssertEqual(target.path, planner.path)
        let book = try XCTUnwrap(library.openNotebook(id: XCTUnwrap(planner.notebookID)) as? CanvasNotebookBackend)
        XCTAssertEqual(target.page, book.plannerPage(date: "2027-W01"))
        model.selected = try XCTUnwrap(DayString.date("2027-04-04"))
        await model.load(library)
        XCTAssertNil(model.snapshot.planner)
    }

    func testAgendaOpensTheStoredPathAndZeroBasedLine() async throws {
        let (library, _) = try fixture()
        let note = try library.createNote(in: "", title: "Work list")
        let store = LibraryStore(backend: library)
        let model = LumenTodayModel()
        await model.load(library, access: LumenAccess(store))
        let item = AgendaEntry(date: model.day, start: nil, end: nil, title: "Review", source: "markdown", path: note.path, line: 4)
        model.openSource(item, store: store)
        XCTAssertEqual(store.presented, .note(path: note.path, line: 4))
    }

    func testRepeatedTickAndUndoReadTheReopenedCheckbox() throws {
        let (library, task) = try fixture()
        try NotebookTasks.setDone(task, true, library: library)
        try NotebookTasks.setDone(task, true, library: library)
        XCTAssertTrue(try checked(task, in: library))
        try NotebookTasks.setDone(task, false, library: library)
        XCTAssertFalse(try checked(task, in: library))
    }

    func testUndoBeforeAndAfterSettleSurvivesReopening() async throws {
        let (library, task) = try fixture()
        let store = LibraryStore(backend: library)
        let model = LumenTodayModel()
        await model.load(library, access: LumenAccess(store))
        let pending = model.tick(task, store: store)
        try XCTUnwrap(store.toast?.action)()
        await pending?.value
        XCTAssertFalse(try checked(task, in: library))
        await model.tick(task, store: store)?.value
        XCTAssertTrue(try checked(task, in: library))
        await model.load(library, access: LumenAccess(store))
        try XCTUnwrap(store.toast?.action)()
        XCTAssertFalse(try checked(task, in: library))
    }

    func testFailedWriteRollsBackAndReportsError() async throws {
        let (library, task) = try fixture()
        let store = LibraryStore(backend: library)
        let model = LumenTodayModel()
        await model.load(library, access: LumenAccess(store))
        let pending = model.tick(task, store: store, delay: .zero)
        _ = try library.trash(task.path)
        await pending?.value
        XCTAssertTrue(model.struck.isEmpty)
        XCTAssertTrue(model.written.isEmpty)
        XCTAssertNil(store.toast)
        XCTAssertNotNil(store.errorMessage)
    }

    func testFailedUndoKeepsTheWrittenState() async throws {
        let (library, task) = try fixture()
        let store = LibraryStore(backend: library)
        let model = LumenTodayModel()
        await model.load(library, access: LumenAccess(store))
        await model.tick(task, store: store, delay: .zero)?.value
        _ = try library.trash(task.path)
        try XCTUnwrap(store.toast?.action)()
        XCTAssertTrue(model.written.contains(task.id))
        XCTAssertNotNil(store.errorMessage)
    }

    func testSwitchWhileSettlingInvalidatesTimerAndUndo() async throws {
        let (library, task) = try fixture()
        let (other, otherTask) = try fixture()
        let store = LibraryStore(backend: library)
        let model = LumenTodayModel()
        await model.load(library, access: LumenAccess(store))
        let pending = model.tick(task, store: store, delay: .milliseconds(50))
        let undo = try XCTUnwrap(store.toast?.action)
        store.closeLibrary()
        let replacement = LibraryStore(backend: other)
        await model.load(other, access: LumenAccess(replacement))
        await pending?.value
        undo()
        XCTAssertTrue(model.struck.isEmpty)
        XCTAssertTrue(model.written.isEmpty)
        XCTAssertFalse(try checked(task, in: library))
        XCTAssertFalse(try checked(otherTask, in: other))
    }
}
#endif
