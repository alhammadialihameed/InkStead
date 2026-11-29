// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// When this device last opened or edited each item, for Recent (item C2).
///
/// The core keeps which items were opened (and follows renames and the
/// trash); the file's modification time says nothing about that: a PDF read
/// for an hour keeps the date it was downloaded, and a sync from another
/// device makes an untouched note look new. So the app keeps its own time
/// per path, on this device only: set when an item opens and again when it
/// is edited here. Recent is ordered by it and shows it.
enum RecentActivity {
    static let key = "recent.activity"
    /// The core keeps 50 recents; a few more here covers renames in between.
    static let limit = 200
    /// Edits arrive per keystroke or stroke; one write per item this often is enough.
    static let editInterval: TimeInterval = 5

    /// Posted by editors that don't know their item's path (the notebook
    /// editor); the library store marks the item it presents.
    static let editedNotification = Notification.Name("org.inkstead.recentActivity.edited")

    /// Posted after a time changed, so Recent can reorder and relabel.
    static let changedNotification = Notification.Name("org.inkstead.recentActivity.changed")

    /// The item was opened, or edited, now.
    static func touch(_ path: String, at date: Date = Date(), defaults: UserDefaults = .standard) {
        guard !path.isEmpty else { return }
        var times = load(defaults)
        times[path] = date.timeIntervalSince1970
        if times.count > limit {
            for (old, _) in times.sorted(by: { $0.value < $1.value }).prefix(times.count - limit) {
                times[old] = nil
            }
        }
        defaults.set(times, forKey: key)
        NotificationCenter.default.post(name: changedNotification, object: nil)
    }

    /// Like `touch`, at most once per `editInterval` per item: for edits.
    static func edited(_ path: String, at date: Date = Date(), defaults: UserDefaults = .standard) {
        if let last = lastActive(path, defaults: defaults), date.timeIntervalSince(last) < editInterval { return }
        touch(path, at: date, defaults: defaults)
    }

    static func lastActive(_ path: String, defaults: UserDefaults = .standard) -> Date? {
        load(defaults)[path].map { Date(timeIntervalSince1970: $0) }
    }

    /// The item (or a folder with everything in it) moved or was renamed.
    static func move(from oldPath: String, to newPath: String, defaults: UserDefaults = .standard) {
        guard oldPath != newPath else { return }
        var times = load(defaults)
        var changed = false
        for (path, time) in times where path == oldPath || LibraryPath.isInside(path, folder: oldPath) {
            times[path] = nil
            times[newPath + path.dropFirst(oldPath.count)] = time
            changed = true
        }
        if changed {
            defaults.set(times, forKey: key)
            NotificationCenter.default.post(name: changedNotification, object: nil)
        }
    }

    /// When the item was last opened or edited here; the file's date for
    /// items opened before this was kept.
    static func date(for entry: LibraryEntry, defaults: UserDefaults = .standard) -> Date {
        lastActive(entry.path, defaults: defaults) ?? entry.modified
    }

    /// The core's recents, newest activity first. Items without a time here
    /// (opened before the app kept times) follow, in the core's order.
    static func ordered(_ entries: [LibraryEntry], defaults: UserDefaults = .standard) -> [LibraryEntry] {
        let times = load(defaults)
        var timed: [(offset: Int, entry: LibraryEntry, time: Double)] = []
        var untimed: [LibraryEntry] = []
        for (offset, entry) in entries.enumerated() {
            if let time = times[entry.path] {
                timed.append((offset, entry, time))
            } else {
                untimed.append(entry)
            }
        }
        timed.sort { a, b in a.time == b.time ? a.offset < b.offset : a.time > b.time }
        return timed.map { $0.entry } + untimed
    }

    private static func load(_ defaults: UserDefaults) -> [String: Double] {
        defaults.dictionary(forKey: key) as? [String: Double] ?? [:]
    }

    // MARK: Clear Recent (flow 1, 1:recent)

    /// When Recent was last cleared on this device: what was opened before it stays out of the list.
    static let clearedKey = "recent.clearedAt"
    /// Items taken off Recent one by one (a swipe), with when; opening one again brings it back.
    static let removedKey = "recent.removed"

    /// Clear Recent: the list empties; the notes themselves stay where they are.
    static func clear(at date: Date = Date(), defaults: UserDefaults = .standard) {
        defaults.set(date.timeIntervalSince1970, forKey: clearedKey)
        defaults.removeObject(forKey: removedKey)
        NotificationCenter.default.post(name: changedNotification, object: nil)
    }

    /// A swipe on a Recent row: that one item leaves the list until it is opened again.
    static func remove(_ path: String, at date: Date = Date(), defaults: UserDefaults = .standard) {
        var removed = defaults.dictionary(forKey: removedKey) as? [String: Double] ?? [:]
        removed[path] = date.timeIntervalSince1970
        defaults.set(removed, forKey: removedKey)
        NotificationCenter.default.post(name: changedNotification, object: nil)
    }

    /// The recents still shown: opened (or edited) here after the last Clear Recent and after their own removal.
    static func visible(_ entries: [LibraryEntry], defaults: UserDefaults = .standard) -> [LibraryEntry] {
        let cleared = defaults.double(forKey: clearedKey)
        let removed = defaults.dictionary(forKey: removedKey) as? [String: Double] ?? [:]
        guard cleared > 0 || !removed.isEmpty else { return entries }
        let times = load(defaults)
        return entries.filter { entry in
            let time = times[entry.path] ?? 0
            return time > cleared && time > (removed[entry.path] ?? 0)
        }
    }
}
