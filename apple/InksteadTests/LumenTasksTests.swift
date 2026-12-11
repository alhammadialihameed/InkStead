// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The Lumen Tasks place (`LumenFlags.tasks`): off by default, its words in three languages, and presentation only:
/// the Lumen views reach no task, reminder or file-writing API; the rows and the quick add call the model as before.
@MainActor
final class LumenTasksTests: XCTestCase {
    func testTheTasksFlagIsOffByDefault() {
        let suite = UserDefaults(suiteName: "LumenTasksTests")!
        suite.removePersistentDomain(forName: "LumenTasksTests")
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [:], allOn: false, launched: []).tasks)
        XCTAssertEqual(LumenArea.tasks.key, "lumen.tasks")
        XCTAssertEqual(LumenFlags.argument(for: .tasks), "-lumen.tasks")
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
        XCTAssertTrue(screen.contains("LumenTaskQuickAdd { text in model.addTask(text, due: DayString.today) }"),
                      "the quick add no longer adds through addTask")
    }

    /// Today's tasks in Knowledge keep the classic row: only the Tasks screen passes `lumen`.
    func testOnlyTheTasksScreenAsksForTheLumenRow() throws {
        let apple = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let shell = try String(contentsOf: apple.appendingPathComponent("Inkstead/Knowledge/KnowledgeShell.swift"), encoding: .utf8)
        XCTAssertFalse(shell.contains("lumen: true"))
    }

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
