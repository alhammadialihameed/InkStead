// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// ORG-20 in the stub core: the same actions on the in-memory library, for
// builds and tests without the core. The core's rules (encrypted notes,
// locked notebooks) live in the core and its tests.

extension StubLibraryBackend: AssistantBackend {
    var assistantShowsNotes: Bool { true }

    func assistantFindNotes(_ query: String, limit: Int, appLocked: Bool) throws -> [AssistantNoteInfo] {
        if appLocked { throw AssistantFailure.locked }
        return try search(query, limit: limit).map { AssistantNoteInfo(path: $0.path, title: $0.title, firstLine: $0.snippet) }
    }

    func assistantOpenNote(_ path: String, appLocked: Bool) throws -> AssistantNoteInfo {
        let entry = try item(path)
        return AssistantNoteInfo(path: entry.path, title: entry.name, firstLine: "")
    }

    func assistantNewNote(text: String, lock: AssistantLock) throws -> String {
        if lock.appLocked && !lock.capturesWhileLocked { throw AssistantFailure.locked }
        let entry = try createNote(in: "", title: "Note \(Int(Date().timeIntervalSince1970))")
        if !text.isEmpty { try openNote(entry.path).setText(text) }
        return entry.path
    }

    func assistantAddToNote(_ path: String, text: String, appLocked: Bool, capturesWhileLocked: Bool) throws {
        if appLocked && !capturesWhileLocked { throw AssistantFailure.locked }
        let note = try openNote(path)
        let old = note.text().trimmingCharacters(in: .whitespacesAndNewlines)
        try note.setText(old.isEmpty ? text : old + "\n\n" + text)
    }

    func assistantNewNotebook(title: String, lock: AssistantLock) throws -> String {
        if lock.appLocked { throw AssistantFailure.locked }
        return try createNotebook(in: "", title: AssistantLibrary.notebookTitle(title)).path
    }

    func assistantAddTask(_ text: String, due: String?, lock: AssistantLock) throws {
        _ = try assistantNewNote(text: "- [ ] " + text + (due.map { " 📅 " + $0 } ?? ""), lock: lock)
    }
}
