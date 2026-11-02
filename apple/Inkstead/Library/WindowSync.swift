// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Edits made in one window show at once in the other windows of the same
/// library (M9, a second window on iPad).
///
/// The windows share one core library, and an item open in two windows is
/// one core object (a note, a notebook page); but each window draws its own
/// copy. After every change a window says so here, and the other windows
/// bring their copy in step with the core: the library lists reload, a
/// note editor takes the core's text, a notebook page redraws what changed.
/// The core sends no event for edits made on this device, so this is the
/// only way they learn of them.
enum WindowSync {
    /// Something in the library changed (object: the `LibraryStore`).
    static let libraryChanged = Notification.Name("org.inkstead.windows.libraryChanged")
    /// A note's text changed (object: the editor model; `pathKey`).
    static let noteChanged = Notification.Name("org.inkstead.windows.noteChanged")
    /// A notebook page changed (object: the editor model; `notebookKey`, `pageKey`).
    static let pageChanged = Notification.Name("org.inkstead.windows.pageChanged")

    static let pathKey = "path"
    static let notebookKey = "notebook"
    static let pageKey = "page"

    static func post(_ name: Notification.Name, from sender: AnyObject, _ info: [String: String] = [:]) {
        NotificationCenter.default.post(name: name, object: sender, userInfo: info)
    }

    /// Observes `name` for changes made by objects other than `owner`.
    static func observe(
        _ name: Notification.Name, for owner: AnyObject, _ handler: @escaping @MainActor ([String: String]) -> Void
    ) -> NSObjectProtocol {
        NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak owner] note in
            guard let owner, (note.object as AnyObject?) !== owner else { return }
            let info = note.userInfo as? [String: String] ?? [:]
            MainActor.assumeIsolated { handler(info) }
        }
    }

    /// The one edit that turns `old` into `new`: the changed middle between
    /// their common start and end, in UTF-16 units. Nil when they are equal.
    static func edit(from old: String, to new: String) -> RemoteTextEdit? {
        guard old != new else { return nil }
        let a = old as NSString
        let b = new as NSString
        let limit = min(a.length, b.length)
        var start = 0
        while start < limit, a.character(at: start) == b.character(at: start) { start += 1 }
        // Never split a surrogate pair.
        func splits(_ s: NSString, at i: Int) -> Bool { i > 0 && i < s.length && UTF16.isTrailSurrogate(s.character(at: i)) }
        if splits(a, at: start) || splits(b, at: start) { start -= 1 }
        var end = 0
        while end < limit - start, a.character(at: a.length - 1 - end) == b.character(at: b.length - 1 - end) { end += 1 }
        if end > 0, splits(a, at: a.length - end) || splits(b, at: b.length - end) { end -= 1 }
        let removed = a.length - end - start
        let inserted = b.substring(with: NSRange(location: start, length: b.length - end - start))
        return RemoteTextEdit(start: start, length: removed, text: inserted)
    }
}
