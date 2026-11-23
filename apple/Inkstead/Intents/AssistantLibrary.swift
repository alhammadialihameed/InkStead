// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// The actions Inkstead offers Siri, Shortcuts and automations (ORG-20). The
// core does the work (`assistant_*`), so all three platforms behave the same:
// encrypted notes and locked notebooks are never offered, found or named,
// Find notes respects "Show notes to the system assistant", and Add to a
// note while the app is locked only works with quick capture while locked.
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

protocol AssistantBackend: AnyObject {
    var assistantShowsNotes: Bool { get }
    func assistantFindNotes(_ query: String, limit: Int) throws -> [AssistantNoteInfo]
    func assistantOpenNote(_ path: String) throws -> AssistantNoteInfo
    /// Returns the new note's path.
    func assistantNewNote(text: String) throws -> String
    func assistantAddToNote(_ path: String, text: String, appLocked: Bool, capturesWhileLocked: Bool) throws
    /// `due` as `YYYY-MM-DD`.
    func assistantAddTask(_ text: String, due: String?) throws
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
