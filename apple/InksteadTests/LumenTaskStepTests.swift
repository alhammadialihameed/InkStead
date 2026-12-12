// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(InksteadCore)
import InksteadCore
import XCTest
@testable import Inkstead

final class LumenTaskStepTests: XCTestCase {
    private func makeTask() throws -> (CoreLibraryBackend, TaskEntry) {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let backend = try CoreLibraryBackend(path: root.appending(path: "notes").path(percentEncoded: false),
                                             appDataDir: root.appending(path: "data").path(percentEncoded: false),
                                             deviceID: newDeviceId())
        let entry = try backend.createNote(in: "", title: "Work")
        let note = try backend.openNote(entry.path)
        try note.setText("- [ ] Publish\n  - [ ] Draft\n    Keep this line\n")
        try note.save()
        return (backend, try XCTUnwrap(try backend.tasks(TaskQuery()).first { $0.text == "Publish" }))
    }

    func testReadAfterRenameAndPreserveNestedLines() throws {
        let (backend, parent) = try makeTask()
        XCTAssertEqual(parent.stepsTotal, 1)
        func read() throws -> TaskSteps { try backend.library.taskSteps(path: parent.path, taskId: parent.id) }
        func edit(_ action: StepEdit) throws {
            try backend.library.editTaskStep(path: parent.path, taskId: parent.id, revision: read().revision, edit: action)
        }
        let first = try XCTUnwrap(read().steps.first)
        try edit(.rename(id: first.id, text: "Review"))
        let updated = try XCTUnwrap(read().steps.first)
        XCTAssertEqual(updated.text, "Review")
        try edit(.setDone(id: updated.id, done: true))
        XCTAssertEqual(try backend.tasks(TaskQuery()).first { $0.id == parent.id }?.stepsDone, 1)
        try edit(.remove(id: updated.id))
        XCTAssertTrue(try backend.openNote(parent.path).text().contains("Keep this line"))
        try edit(.add(text: "Send"))
        XCTAssertEqual(try read().steps.map(\.text), ["Send"])
    }

    @MainActor
    func testInvalidStepShowsTheTranslatedExplanation() throws {
        let (backend, parent) = try makeTask()
        let previous = try backend.library.taskSteps(path: parent.path, taskId: parent.id)
        XCTAssertThrowsError(try backend.library.editTaskStep(path: parent.path, taskId: parent.id,
                                                            revision: previous.revision, edit: .add(text: "Review [due:: 2026-01-01]"))) { error in
            XCTAssertEqual(LumenTaskSteps.editMessage(error), LumenTasksStrings.tr("Use a single line without task fields."))
        }
        XCTAssertEqual(try backend.library.taskSteps(path: parent.path, taskId: parent.id).revision, previous.revision)
    }

    func testStaleEditCannotOverwriteANote() throws {
        let (backend, parent) = try makeTask()
        let old = try backend.library.taskSteps(path: parent.path, taskId: parent.id)
        let note = try backend.openNote(parent.path)
        try note.setText(note.text() + "New paragraph\n")
        XCTAssertThrowsError(try backend.library.editTaskStep(path: parent.path, taskId: parent.id,
                                                            revision: old.revision, edit: .add(text: "Lost"))) { error in
            XCTAssertTrue(error.userMessage.contains("note changed"))
        }
        XCTAssertTrue(note.text().hasSuffix("New paragraph\n"))
    }
}
#endif
