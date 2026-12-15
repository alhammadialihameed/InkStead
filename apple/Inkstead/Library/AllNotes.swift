// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// All notes is every note in the library, across its folders, with no folder tiles (flow 1, decision 4,
/// 2026-11-26), pinned ones first (decision 5). The core lists one folder at a time, so the app walks the folders,
/// within bounds so a huge library never makes the home slow (as `TodayItems`). Runs off the main thread.
enum AllNotes {
    static let folderLimit = 500
    static let entryLimit = 10_000

    /// Every note, notebook and file under the library's top, sorted as `sort` asks, pinned first.
    static func list(_ backend: LibraryBackend, sort: SortSpec,
                     didList: (String, Int) -> Void = { _, _ in }) -> (notes: [LibraryEntry], hasFolders: Bool) {
        // The pin is read from the library's pinned list: a listed item may not carry it (batch 3: a notebook pinned
        // from its menu didn't lead All notes).
        let pinned = pinnedPaths(backend)
        var notes: [LibraryEntry] = []
        let result = walk(backend, didList: didList) { item in
            var entry = item
            if pinned.contains(entry.path) { entry.pinned = true }
            notes.append(entry)
        }
        return (sorted(notes, by: sort), result.hasFolders)
    }

    /// Every note, notebook and file, the newest change first: what a picker offers after the recents.
    static func newestFirst(_ backend: LibraryBackend) -> [LibraryEntry] {
        list(backend, sort: SortSpec(key: .modified, ascending: false, foldersFirst: false)).notes
    }

    /// A picker's list with no search (Make cards from a note, the [[ link picker): the recents, then the other
    /// notes once each, `limit` in all. The quick switcher gives only the recents for an empty search, and a library
    /// where nothing was opened yet has none (M12d: "no notes to pick", "[[ did not offer the notes").
    static func recentsFirst(_ recents: [LibraryEntry], then rest: [LibraryEntry], limit: Int) -> [LibraryEntry] {
        let listed = Set(recents.map(\.path))
        return Array((recents + rest.filter { !listed.contains($0.path) }).prefix(limit))
    }

    /// The paths of the pinned items.
    static func pinnedPaths(_ backend: LibraryBackend) -> Set<String> {
        Set(((try? backend.pinnedItems()) ?? []).map(\.path))
    }

    /// `entries` with their pins from the library's pinned list.
    static func markPinned(_ entries: [LibraryEntry], _ backend: LibraryBackend) -> [LibraryEntry] {
        let pinned = pinnedPaths(backend)
        return entries.map { entry in
            var entry = entry
            if pinned.contains(entry.path) { entry.pinned = true }
            return entry
        }
    }

    /// Counts need the same traversal limits as the list, but no pin lookup,
    /// materialized result or localized sorting of thousands of titles.
    static func count(_ backend: LibraryBackend) -> Int {
        walk(backend, didList: { _, _ in }, visit: { _ in }).count
    }

    private static func walk(_ backend: LibraryBackend, didList: (String, Int) -> Void,
                             visit: (LibraryEntry) -> Void) -> (count: Int, hasFolders: Bool) {
        var folders = [""]
        var visited = 0
        var count = 0
        var hasFolders = false
        while !folders.isEmpty, visited < folderLimit, count < entryLimit {
            let folder = folders.removeFirst()
            visited += 1
            guard let children = try? backend.listFolder(folder, sort: SortSpec()) else { continue }
            let queued = folders.count
            for entry in children {
                if entry.kind == .folder {
                    hasFolders = true
                    folders.append(entry.path)
                } else if count < entryLimit {
                    count += 1
                    visit(entry)
                }
            }
            // The shelf needs direct subfolder counts, without another walk of the library.
            didList(folder, folders.count - queued)
        }
        return (count, hasFolders)
    }

    /// `entries` in the order `sort` asks, then pinned first (keeping that order within each group). Folders first
    /// where `sort.foldersFirst`, as the core orders one folder.
    static func sorted(_ entries: [LibraryEntry], by sort: SortSpec) -> [LibraryEntry] {
        let ordered = entries.sorted { a, b in
            let order = compare(a, b, key: sort.key)
            if order == .orderedSame { return a.name.localizedStandardCompare(b.name) == .orderedAscending }
            return sort.ascending ? order == .orderedAscending : order == .orderedDescending
        }
        return pinnedFirst(ordered, foldersFirst: sort.foldersFirst)
    }

    /// Pinned items first, each group in the order it came in; folders lead each group when asked.
    static func pinnedFirst(_ entries: [LibraryEntry], foldersFirst: Bool = true) -> [LibraryEntry] {
        func rank(_ entry: LibraryEntry) -> Int {
            (entry.pinned ? 0 : 2) + (foldersFirst && entry.kind != .folder ? 1 : 0)
        }
        return entries.enumerated()
            .sorted { rank($0.element) != rank($1.element) ? rank($0.element) < rank($1.element) : $0.offset < $1.offset }
            .map(\.element)
    }

    private static func compare(_ a: LibraryEntry, _ b: LibraryEntry, key: SortKey) -> ComparisonResult {
        func order<T: Comparable>(_ x: T, _ y: T) -> ComparisonResult { x < y ? .orderedAscending : x > y ? .orderedDescending : .orderedSame }
        switch key {
        case .name: return a.name.localizedStandardCompare(b.name)
        case .modified: return order(a.modifiedMs, b.modifiedMs)
        case .created: return order(a.createdMs, b.createdMs)
        case .size: return order(a.size, b.size)
        case .kind: return order(a.kind.rawValue, b.kind.rawValue)
        }
    }
}
