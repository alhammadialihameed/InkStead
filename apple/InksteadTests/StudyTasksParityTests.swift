// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

@MainActor
final class StudyTasksParityTests: XCTestCase {
    #if canImport(InksteadCore)
    func testTimerPresetsStartTheExpectedPhaseForTheSubject() throws {
        try withLibrary { library in
            let study = try XCTUnwrap(library.study)
            let subject = "School/Biology.ink"
            let expected: [(String, Int64)] = [("focus", 1_500_000), ("short-break", 300_000), ("long-break", 900_000), ("stopwatch", 0)]
            XCTAssertEqual(StudyTimerPreset.allCases.count, expected.count)
            for (preset, phase) in zip(StudyTimerPreset.allCases, expected) {
                let state = try study.timerStart(phase: preset.rawValue, subject: subject, nowMs: 1_000)
                XCTAssertEqual(state.phase, phase.0)
                XCTAssertEqual(state.durationMs, phase.1)
                XCTAssertEqual(state.subject, subject)
                _ = try study.timerStop(nowMs: 2_000)
            }
        }
    }

    func testCreateTodoInSelectedFolderWithoutAddingATaskOrReplacingAnExistingFile() throws {
        try withLibrary { library in
            let folder = try library.createFolder(in: "", name: "School")
            let path = TodoFile.path(in: folder.path)
            XCTAssertFalse(try TodoFile.exists(path, in: library))
            try TodoFile.create(path, in: library)
            XCTAssertTrue(try TodoFile.exists(path, in: library))
            XCTAssertEqual(try library.openNote(path).text(), "")
            try library.knowledge?.todoAdd(path, text: "Read a chapter")
            let saved = try library.openNote(path).text()
            try TodoFile.create(path, in: library)
            XCTAssertEqual(try library.openNote(path).text(), saved)
            XCTAssertFalse(try TodoFile.exists("todo.txt", in: library))
        }
    }

    private func withLibrary(_ test: (LibraryBackend) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-flow69-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try test(CoreBridge.openLibrary(path: folder.path(percentEncoded: false)))
    }
    #endif

    func testUnreadableQuestionAllowsTypingAndDoesNotOverwriteManualText() throws {
        var draft = CardDraft(convertQuestion: true)
        XCTAssertTrue(draft.acceptQuestionRecognition(" \n"))
        XCTAssertEqual(draft.questionText, "")
        draft.questionText = "What is osmosis?"
        XCTAssertFalse(draft.acceptQuestionRecognition("A late result"))
        XCTAssertEqual(draft.questionText, "What is osmosis?")
    }

    func testUncheckAllClearsCompletionDatesAndKeepsOtherFields() {
        let input = "# Groceries\n\n- [X] Bread [completion:: 2026-10-25] [due:: 2026-10-31]\n- [ ] Milk\n"
        XCTAssertEqual(ChecklistBatch(input).uncheckAll(),
                       "# Groceries\n\n- [ ] Bread [due:: 2026-10-31]\n- [ ] Milk\n")
    }

    func testDeleteCheckedItemsRemovesTheirSubitemsAndPreservesOpenItemsAndCode() {
        let input = "- [x] Bread\r\n  - [ ] Whole wheat\r\n- [ ] Milk\r\n  - [x] Skimmed\r\n\r\n```md\r\n- [x] Example\r\n```\r\n"
        XCTAssertEqual(ChecklistBatch(input).deleteChecked(),
                       "- [ ] Milk\r\n\r\n```md\r\n- [x] Example\r\n```\r\n")
    }

    func testCopyChecklistUsesPlainTaskTextInListOrder() {
        let input = "# Groceries\n- [ ] [[Shopping/Bread|Bread]] 📅 2026-10-31\n  - [x] Whole wheat\n"
        XCTAssertEqual(ChecklistBatch(input).plainText, "☐ Bread\n  ✓ Whole wheat")
    }

    func testBulkActionInARegularNoteLeavesOtherListsAlone() {
        let input = "## Groceries\n- [x] Bread\n- [ ] Milk\n\n## Errands\n- [x] Post the letter\n"
        XCTAssertEqual(ChecklistBatch(input, around: 2).deleteChecked(),
                       "## Groceries\n- [ ] Milk\n\n## Errands\n- [x] Post the letter\n")
    }
}
