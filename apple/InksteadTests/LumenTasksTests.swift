// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead
#if canImport(InksteadCore)
import InksteadCore
#endif

/// The Lumen Tasks place (`LumenFlags.tasks`): its words in three languages, and presentation only:
/// the Lumen views reach no task, reminder or file-writing API; the rows and the quick add call the model as before.
@MainActor
final class LumenTasksTests: XCTestCase {
    func testOpenSummaryCountsSourcesSeparatelyFromTasks() {
        XCTAssertEqual(TasksModel.openSummary(count: 0, sources: 0), KL.tr("\(0) open"))
        XCTAssertEqual(TasksModel.openSummary(count: 2, sources: 1), KL.tr("\(2) open, from one source"))
        XCTAssertEqual(TasksModel.openSummary(count: 2, sources: 2), KL.tr("\(2) open, from \(2) notes and files"))
    }

    func testTasksUsesLumenByDefault() {
        XCTAssertTrue(LumenFlags.shared.tasks)
        XCTAssertEqual(LumenArea.tasks.key, "lumen.tasks")
    }

    /// The Lumen views draw: no reminder scheduling, ReminderPrivacy, task line writing or checkbox toggling of their
    /// own. The Tasks screen still ticks through `setDone`, dates through `setFields` and adds through `addTask`.
    func testTheLumenViewsOnlyDraw() throws {
        let apple = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let lumen = try String(contentsOf: apple.appendingPathComponent("Inkstead/Lumen/Tasks/LumenTasks.swift"), encoding: .utf8)
        for call in ["ReminderScheduler", "ReminderPrivacy", "TaskLineWriter", "NotebookTasks", "setDone(", "setFields(",
                     "addTask(", "knowledge", "openNote(", "Keychain"] {
            XCTAssertFalse(lumen.contains(call), "LumenTasks.swift reaches \(call)")
        }
        let screen = try String(contentsOf: apple.appendingPathComponent("Inkstead/Tasks/TasksScreen.swift"), encoding: .utf8)
        XCTAssertTrue(screen.contains("onToggle: { model.setDone(task, !task.done) }"), "the row no longer ticks through setDone")
        XCTAssertTrue(screen.contains("LumenTaskQuickAdd(onAdd: model.quickAdd)"),
                      "the quick add no longer adds through addTask")
    }

    /// Today's tasks in Knowledge keep the classic row: only the Tasks screen passes `lumen`.
    func testOnlyTheTasksScreenAsksForTheLumenRow() throws {
        let apple = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let shell = try String(contentsOf: apple.appendingPathComponent("Inkstead/Knowledge/KnowledgeShell.swift"), encoding: .utf8)
        XCTAssertFalse(shell.contains("lumen: true"))
    }

    #if canImport(InksteadCore)
    func testDraftUsesCoreDatesAndPreservesProjectsAndContexts() {
        for (language, phrase) in [("en", "tomorrow at 5pm"), ("nl", "morgen om 17:00"), ("ar", "غداً الساعة 5")] {
            let draft = TasksModel.Draft("Read 𝄞 \(phrase) +thesis @home", lang: language)
            XCTAssertEqual(draft.title, "Read 𝄞 +thesis @home")
            XCTAssertEqual(draft.tokens, ["+thesis", "@home"])
            XCTAssertEqual(draft.due, DayString.adding(days: 1, to: DayString.today))
            XCTAssertEqual(draft.time, "17:00")
        }
        XCTAssertEqual(TasksModel.Draft("Tomorrow call Sam at 5pm", lang: "en").title, "call Sam")
        let plain = TasksModel.Draft("  Water plants  ", lang: "en")
        XCTAssertEqual(plain.line, "Water plants")
        XCTAssertEqual(plain.due, DayString.today)
    }

    func testCurrentCoreExcludesTemplatesAndQuizChoicesAndListsRealTasks() async throws {
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let library = try CoreLibraryBackend(path: temp.appending(path: "notes").path(percentEncoded: false),
                                             appDataDir: temp.appending(path: "data").path(percentEncoded: false),
                                             deviceID: newDeviceId())
        _ = try library.createFolder(in: "", name: "Templates")
        for (folder, title, body) in [
            ("Templates", "Plan", "- [ ] {{cursor}}\n"),
            ("", "Quiz", "---\ntags: [quiz]\n---\n## Question?\n- [x] True\n- [ ] False\n"),
            ("", "Work", "- [ ] Read\n- [x] Write\n")
        ] {
            let item = try library.createNote(in: folder, title: title)
            let note = try library.openNote(item.path)
            try note.setText(body)
            try note.save()
        }
        let model = TasksModel(library: library)
        model.list = .all
        await model.load()
        XCTAssertEqual(model.visible.map(\.text), ["Read"])
        model.list = .done
        XCTAssertEqual(model.visible.map(\.text), ["Write"])
        let draft = TasksModel.Draft("Review tomorrow at 5pm +thesis", lang: "en")
        try XCTUnwrap(library.knowledge).todoAdd("todo.txt", text: draft.line + " due:" + draft.due)
        await model.load()
        model.list = .upcoming
        let upcoming = try XCTUnwrap(model.visible.first)
        XCTAssertEqual(upcoming.projects, ["thesis"])
        XCTAssertEqual(upcoming.reminder, draft.due + " 17:00")
        var task = upcoming
        task.priority = 1
        XCTAssertTrue(LumenTaskList.flagged.contains(task, today: DayString.today))
        XCTAssertTrue(LumenTaskList.today.contains(task, today: draft.due))
        XCTAssertFalse(LumenTaskList.upcoming.contains(task, today: draft.due))
    }
    #endif

    func testItsStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Tasks/LumenTasks.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
    }
}
