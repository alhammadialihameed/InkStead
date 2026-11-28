// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// The actions Inkstead offers Siri, Shortcuts and automations (ORG-20). The
// core does the work (`assistant_*`), so all three platforms behave the same:
// encrypted notes and locked notebooks are never offered, found or named,
// Find notes respects "Show notes to the system assistant". While the app is
// locked Find notes shows nothing, Open a note shows no text, and New note,
// Add to a note and Add a task only work with quick capture while locked;
// New notebook doesn't work while locked at all.
//
// Privacy: the system sees the titles and first lines of the notes it finds,
// on the device, and only while the setting is on.

/// A note as Siri and Shortcuts see it.
struct AssistantNoteInfo: Hashable {
    var path: String
    var title: String
    var firstLine: String
}

enum AssistantFailure: LocalizedError {
    case noLibrary
    case locked
    case notFound

    var errorDescription: String? {
        switch self {
        case .noLibrary: "Open Inkstead once first."
        case .locked: "Inkstead is locked."
        case .notFound: "That note can't be found."
        }
    }
}

/// The app lock as the actions see it.
struct AssistantLock: Equatable {
    var appLocked: Bool
    var capturesWhileLocked: Bool

    static let open = AssistantLock(appLocked: false, capturesWhileLocked: false)

    @MainActor static var now: AssistantLock {
        let lock = AppLockController.shared
        return AssistantLock(appLocked: lock.isLockedNow, capturesWhileLocked: lock.capturesWhileLocked)
    }
}

protocol AssistantBackend: AnyObject {
    var assistantShowsNotes: Bool { get }
    func assistantFindNotes(_ query: String, limit: Int, appLocked: Bool) throws -> [AssistantNoteInfo]
    func assistantOpenNote(_ path: String, appLocked: Bool) throws -> AssistantNoteInfo
    /// Returns the new note's path.
    func assistantNewNote(text: String, lock: AssistantLock) throws -> String
    func assistantAddToNote(_ path: String, text: String, appLocked: Bool, capturesWhileLocked: Bool) throws
    /// `due` as `YYYY-MM-DD`.
    func assistantAddTask(_ text: String, due: String?, lock: AssistantLock) throws
    /// Returns the new notebook's path. Refused while the app is locked: a notebook isn't quick capture,
    /// so "capture while locked" doesn't open this door.
    func assistantNewNotebook(title: String, lock: AssistantLock) throws -> String
}

/// The library the actions use: the one the app has open.
enum AssistantLibrary {
    private static let lock = NSLock()
    nonisolated(unsafe) private static weak var open: AnyObject?

    static var current: AssistantBackend? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return open as? AssistantBackend
        }
        set {
            lock.lock()
            open = newValue
            lock.unlock()
        }
    }

    static func require() throws -> AssistantBackend {
        guard let library = current else { throw AssistantFailure.noLibrary }
        return library
    }

    /// The title a new notebook gets: what the person said, else "Untitled notebook".
    static func notebookTitle(_ title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? L10n.tr("Untitled notebook") : trimmed
    }

    /// `YYYY-MM-DD` for a due date.
    static func day(_ date: Date?) -> String? {
        guard let date else { return nil }
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
}
