// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UIKit

// The in-memory library of the stub core: a folder tree with notes, notebooks
// and files, a trash, recents, and simple versions of search, tags and links.
// It follows the core's contract closely enough for the app and the unit tests;
// nothing is written to disk.

final class StubLibraryBackend: LibraryBackend {
    /// This library's id: each stub library is a library of its own, as each core library has its own id.
    let stubLibraryID = "stub-" + UUID().uuidString

    fileprivate final class Node {
        var path: String
        var kind: EntryKind
        var createdMs: Int64
        var modifiedMs: Int64
        var text = ""
        var data: Data?
        var notebook: StubNotebookBackend?
        // M9: looks and pin, as the manifest keeps them.
        var color: String?
        var symbol: String?
        var cover: String?
        var pinnedAt: Int64?

        init(path: String, kind: EntryKind) {
            self.path = path
            self.kind = kind
            createdMs = nowMs()
            modifiedMs = createdMs
        }

        var displayName: String {
            switch kind {
            case .note: LibraryPath.stem(path)
            case .notebook: notebook?.title ?? LibraryPath.stem(path)
            case .folder, .file: LibraryPath.lastComponent(path)
            }
        }

        func touch() {
            modifiedMs = max(nowMs(), modifiedMs + 1)
        }
    }

    private struct Trashed {
        var item: TrashItem
        /// The trashed item first, then its contents, with their paths at the
        /// time of deletion.
        var nodes: [Node]
    }

    private var nodes: [String: Node] = [:]
    private var trashed: [Trashed] = []
    private var recents: [String] = []
    private var savedSearches: [String: SavedSearchEntry] = [:]
    private var presets: [InkPreset] = StubLibraryBackend.defaultPresets
    /// Sync as the stub fakes it; see StubSync.swift. Guarded by `locked`.
    var syncState = StubSyncState()
    let events = LibraryEventHub()

    /// One library for the whole run of the app, so notes survive closing the editor.
    static let shared = StubLibraryBackend()

    var isStub: Bool { true }

    /// The six default presets of PEN-09.
    static var defaultPresets: [InkPreset] {
        [
            InkPreset(id: "pp-ballpoint-black", name: "Black",
                      style: InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: Float(Units.mm(0.5)))),
            InkPreset(id: "pp-ballpoint-blue", name: "Blue",
                      style: InkStyle(tool: .ballpoint, color: "#1F5FBFFF", width: Float(Units.mm(0.5)))),
            InkPreset(id: "pp-ballpoint-red", name: "Red",
                      style: InkStyle(tool: .ballpoint, color: "#D62828FF", width: Float(Units.mm(0.5)))),
            InkPreset(id: "pp-fountain-black", name: "Fountain",
                      style: InkStyle(tool: .fountain, color: "#1A1A1AFF", width: Float(Units.mm(0.7)))),
            InkPreset(id: "pp-pencil-gray", name: "Pencil",
                      style: InkStyle(tool: .pencil, color: "#6B6B6BFF", width: Float(Units.mm(0.6)))),
            InkPreset(id: "pp-highlighter-yellow", name: "Marker",
                      style: InkStyle(tool: .highlighter, color: "#FFE14DFF", width: Float(Units.mm(5)))),
        ]
    }

    // MARK: Ink (M1)

    func listNotebooks() throws -> [NotebookItem] {
        locked {
            nodes.values.filter { $0.kind == .notebook }
                .compactMap { node in entry(node).notebookItem }
                .sorted { $0.modified > $1.modified }
        }
    }

    func createNotebook(title: String) throws -> NotebookItem {
        let entry = try createNotebook(in: "", title: title)
        guard let item = entry.notebookItem else { throw StubError.invalid("notebook") }
        return item
    }

    func movePages(from: String, pageIDs: [String], to: String) throws -> [String] {
        guard from != to,
              let source = try openNotebook(id: from) as? StubNotebookBackend,
              let target = try openNotebook(id: to) as? StubNotebookBackend else { throw StubError.notFound(to) }
        var copies: [String] = []
        for id in pageIDs {
            let copy = try locked { try source.store(id).copy() }
            locked { target.order.append(copy) }
            copies.append(copy.id)
            try source.deletePage(id: id)
        }
        return copies
    }

    func undoMovePages(from: String, pageIDs: [String], to: String, copies: [String]) throws {
        guard let source = try openNotebook(id: from) as? StubNotebookBackend,
              let target = try openNotebook(id: to) as? StubNotebookBackend else { throw StubError.notFound(to) }
        for id in pageIDs { _ = try source.restorePage(id: id) }
        locked { target.order.removeAll { copies.contains($0.id) } }
    }

    func openNotebook(id: String) throws -> NotebookBackend {
        try locked {
            guard let node = nodes.values.first(where: { $0.notebook?.id == id }), let notebook = node.notebook else {
                throw StubError.notFound(id)
            }
            // M9: a locked notebook opens only after Face ID or the passcode.
            if StubEncryptionState.shared.isClosedNotebook(node.path) { throw StubEncryptionError.locked }
            return notebook
        }
    }

    func penPresets() throws -> [InkPreset] {
        locked { presets }
    }

    func setPenPresets(_ presets: [InkPreset]) throws {
        locked { self.presets = presets }
    }

    func strokeOutline(style: InkStyle, points: [InkSample]) -> [Float] {
        StubGeometry.outline(style: style, points: points)
    }

    func builtinTemplates() -> [String] {
        PaperTemplate.fallbackNames
    }

    // MARK: Tree

    private func entry(_ node: Node) -> LibraryEntry {
        let children = node.kind == .folder ? nodes.values.filter { LibraryPath.parent($0.path) == node.path }.count : 0
        let size: UInt64
        switch node.kind {
        case .note: size = UInt64(node.text.utf8.count)
        case .file: size = UInt64(node.data?.count ?? 0)
        case .folder, .notebook: size = 0
        }
        return LibraryEntry(
            path: node.path, name: node.displayName, kind: node.kind, parent: LibraryPath.parent(node.path),
            modifiedMs: node.modifiedMs, createdMs: node.createdMs, size: size,
            childCount: children, notebookID: node.notebook?.id,
            encrypted: StubEncryptionState.shared.isEncrypted(node.path),
            color: node.kind == .folder ? node.color : nil,
            symbol: node.kind == .folder ? node.symbol : nil,
            cover: node.kind == .notebook ? node.cover : nil,
            pinned: node.pinnedAt != nil,
            locked: StubEncryptionState.shared.isLockedNotebook(node.path),
            titleHidden: node.kind == .notebook && StubEncryptionState.shared.hidesTitle(node.path)
        )
    }

    private func normalized(_ path: String) -> String {
        path.precomposedStringWithCanonicalMapping
    }

    private func requireFolder(_ path: String) throws {
        guard path.isEmpty || nodes[path]?.kind == .folder else { throw StubError.notFound(path) }
    }

    private func lookup(_ path: String) throws -> Node {
        guard let node = nodes[normalized(path)] else { throw StubError.notFound(path) }
        return node
    }

    /// A file name that is free in `parent`, "Name (2).md" style.
    private func uniqueName(_ stem: String, ext: String, in parent: String) -> String {
        func name(_ n: Int) -> String {
            let base = n == 1 ? stem : "\(stem) (\(n))"
            return ext.isEmpty ? base : "\(base).\(ext)"
        }
        var n = 1
        while nodes.keys.contains(where: { $0.lowercased() == LibraryPath.join(parent, name(n)).lowercased() }) {
            n += 1
        }
        return name(n)
    }

    private func cleanName(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/"), !trimmed.hasPrefix(".") else {
            throw StubError.invalid("name \"\(name)\"")
        }
        return normalized(trimmed)
    }

    private func insert(_ node: Node) -> LibraryEntry {
        node.path = normalized(node.path)
        nodes[node.path] = node
        nodes[LibraryPath.parent(node.path)]?.touch()
        return entry(node)
    }

    func listFolder(_ path: String, sort: SortSpec) throws -> [LibraryEntry] {
        try locked {
            let folder = normalized(path)
            try requireFolder(folder)
            let children = nodes.values.filter { LibraryPath.parent($0.path) == folder }.map(entry)
            // Pinned items first, each group in the chosen order (M9).
            let sorted = StubLibraryBackend.sorted(children, by: sort)
            return sorted.filter(\.pinned) + sorted.filter { !$0.pinned }
        }
    }

    /// Sorts like the core: natural, case-insensitive names; folders first when asked.
    static func sorted(_ items: [LibraryEntry], by sort: SortSpec) -> [LibraryEntry] {
        func byName(_ a: LibraryEntry, _ b: LibraryEntry) -> Bool {
            a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        func kindRank(_ kind: EntryKind) -> Int {
            switch kind {
            case .folder: 0
            case .notebook: 1
            case .note: 2
            case .file: 3
            }
        }
        return items.sorted { a, b in
            if sort.foldersFirst, (a.kind == .folder) != (b.kind == .folder) {
                return a.kind == .folder
            }
            let order: ComparisonResult
            switch sort.key {
            case .name: order = a.name.localizedStandardCompare(b.name)
            case .modified: order = a.modifiedMs == b.modifiedMs ? .orderedSame : (a.modifiedMs < b.modifiedMs ? .orderedAscending : .orderedDescending)
            case .created: order = a.createdMs == b.createdMs ? .orderedSame : (a.createdMs < b.createdMs ? .orderedAscending : .orderedDescending)
            case .size: order = a.size == b.size ? .orderedSame : (a.size < b.size ? .orderedAscending : .orderedDescending)
            case .kind: order = kindRank(a.kind) == kindRank(b.kind) ? .orderedSame : (kindRank(a.kind) < kindRank(b.kind) ? .orderedAscending : .orderedDescending)
            }
            if order == .orderedSame { return byName(a, b) }
            return sort.ascending ? order == .orderedAscending : order == .orderedDescending
        }
    }

    func item(_ path: String) throws -> LibraryEntry {
        try locked { try entry(lookup(path)) }
    }

    func createFolder(in parent: String, name: String) throws -> LibraryEntry {
        try locked {
            let parent = normalized(parent)
            try requireFolder(parent)
            let name = uniqueName(try cleanName(name), ext: "", in: parent)
            return insert(Node(path: LibraryPath.join(parent, name), kind: .folder))
        }
    }

    func createNote(in parent: String, title: String) throws -> LibraryEntry {
        try locked {
            let parent = normalized(parent)
            try requireFolder(parent)
            let name = uniqueName(try cleanName(title), ext: "md", in: parent)
            // Like the core, a new note starts with its title as a heading.
            let node = Node(path: LibraryPath.join(parent, name), kind: .note)
            node.text = "# \(LibraryPath.stem(name))\n"
            return insert(node)
        }
    }

    func createNotebook(in parent: String, title: String) throws -> LibraryEntry {
        try locked {
            let parent = normalized(parent)
            try requireFolder(parent)
            let clean = try cleanName(title)
            let name = uniqueName(clean, ext: "ink", in: parent)
            let node = Node(path: LibraryPath.join(parent, name), kind: .notebook)
            node.notebook = StubNotebookBackend(id: newID("b"), title: LibraryPath.stem(name))
            return insert(node)
        }
    }

    func rename(_ path: String, to newName: String) throws -> LibraryEntry {
        try locked {
            let node = try lookup(path)
            let oldPath = node.path
            let parent = LibraryPath.parent(oldPath)
            var name = try cleanName(newName)
            switch node.kind {
            case .note:
                if name.lowercased().hasSuffix(".md") { name = String(name.dropLast(3)) }
                name += ".md"
            case .notebook: name += ".ink"
            case .folder: break
            case .file:
                // Keep the extension when the new name leaves it out.
                let ext = LibraryPath.lastComponent(oldPath).split(separator: ".").last.map(String.init) ?? ""
                if LibraryPath.lastComponent(oldPath).contains("."), !name.lowercased().hasSuffix("." + ext.lowercased()) {
                    name += "." + ext
                }
            }
            let newPath = LibraryPath.join(parent, name)
            if newPath == oldPath { return entry(node) }
            if newPath.lowercased() != oldPath.lowercased(),
               nodes.keys.contains(where: { $0.lowercased() == newPath.lowercased() }) {
                throw StubError.invalid("\"\(name)\" already exists")
            }
            relocate(from: oldPath, to: newPath)
            if node.kind == .note {
                updateLinks(oldStem: LibraryPath.stem(oldPath), newStem: LibraryPath.stem(newPath))
            }
            node.touch()
            return entry(node)
        }
    }

    func move(_ path: String, to newParent: String) throws -> LibraryEntry {
        try locked {
            let node = try lookup(path)
            let target = normalized(newParent)
            try requireFolder(target)
            if node.kind == .folder, target == node.path || target.hasPrefix(node.path + "/") {
                throw StubError.invalid("a folder can't move into itself")
            }
            let name = LibraryPath.lastComponent(node.path)
            if LibraryPath.parent(node.path) == target { return entry(node) }
            let newPath = LibraryPath.join(target, name)
            if nodes[newPath] != nil { throw StubError.invalid("\"\(name)\" already exists there") }
            relocate(from: node.path, to: newPath)
            return entry(node)
        }
    }

    /// Moves a node and everything inside it to a new path.
    private func relocate(from oldPath: String, to newPath: String) {
        let affected = nodes.values.filter { $0.path == oldPath || $0.path.hasPrefix(oldPath + "/") }
        for node in affected {
            nodes[node.path] = nil
            node.path = newPath + node.path.dropFirst(oldPath.count)
        }
        for node in affected {
            nodes[node.path] = node
        }
        recents = recents.map { $0 == oldPath || $0.hasPrefix(oldPath + "/") ? newPath + $0.dropFirst(oldPath.count) : $0 }
    }

    /// Points `[[Old]]` links at the renamed note, keeping anchors and aliases.
    private func updateLinks(oldStem: String, newStem: String) {
        let pattern = "(!?\\[\\[)" + NSRegularExpression.escapedPattern(for: oldStem) + "(?=[\\]|#])"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return }
        for node in nodes.values where node.kind == .note {
            let range = NSRange(location: 0, length: (node.text as NSString).length)
            let template = "$1" + NSRegularExpression.escapedTemplate(for: newStem)
            let updated = regex.stringByReplacingMatches(in: node.text, range: range, withTemplate: template)
            if updated != node.text {
                node.text = updated
                node.touch()
            }
        }
    }

    func importFile(at sourcePath: String, into parent: String) throws -> LibraryEntry {
        try locked {
            let parent = normalized(parent)
            try requireFolder(parent)
            let url = URL(fileURLWithPath: sourcePath)
            let data = try Data(contentsOf: url)
            let ext = url.pathExtension.lowercased()
            let stem = url.deletingPathExtension().lastPathComponent
            if ext == "md" || ext == "markdown" {
                let node = Node(path: LibraryPath.join(parent, uniqueName(stem, ext: "md", in: parent)), kind: .note)
                node.text = String(decoding: data, as: UTF8.self)
                return insert(node)
            }
            let node = Node(path: LibraryPath.join(parent, uniqueName(stem, ext: ext, in: parent)), kind: .file)
            node.data = data
            return insert(node)
        }
    }

    // MARK: Trash

    private func refreshed(_ item: TrashItem) -> TrashItem {
        var item = item
        let days = Int((nowMs() - item.trashedMs) / 86_400_000)
        item.daysLeft = max(0, 30 - days)
        return item
    }

    func trash(_ path: String) throws -> TrashItem {
        try locked {
            let node = try lookup(path)
            let affected = nodes.values
                .filter { $0.path == node.path || $0.path.hasPrefix(node.path + "/") }
                .sorted { $0.path.count < $1.path.count }
            for n in affected { nodes[n.path] = nil }
            // Recents keep trashed items (hidden while in the trash), so a
            // restore brings them back, as the core does.
            let item = TrashItem(
                id: newID("t"), name: node.displayName, kind: node.kind,
                originalParent: LibraryPath.parent(node.path), trashedMs: nowMs(), daysLeft: 30
            )
            trashed.append(Trashed(item: item, nodes: affected))
            return item
        }
    }

    func listTrash() throws -> [TrashItem] {
        locked { trashed.map { refreshed($0.item) }.sorted { $0.trashedMs > $1.trashedMs } }
    }

    func restoreTrash(id: String) throws -> LibraryEntry {
        try locked {
            guard let index = trashed.firstIndex(where: { $0.item.id == id }) else { throw StubError.notFound(id) }
            let entry = trashed.remove(at: index)
            guard let top = entry.nodes.first else { throw StubError.notFound(id) }
            let oldPath = top.path
            let parent = nodes[entry.item.originalParent]?.kind == .folder ? entry.item.originalParent : ""
            let name = LibraryPath.lastComponent(oldPath)
            let ext = top.kind == .folder ? "" : (name.contains(".") ? String(name[name.index(after: name.lastIndex(of: ".")!)...]) : "")
            let stem = ext.isEmpty ? name : LibraryPath.stem(name)
            let newPath = LibraryPath.join(parent, uniqueName(stem, ext: ext, in: parent))
            for node in entry.nodes {
                node.path = newPath + node.path.dropFirst(oldPath.count)
                nodes[node.path] = node
            }
            if newPath != oldPath {
                recents = recents.map { LibraryPath.isInside($0, folder: oldPath) ? newPath + $0.dropFirst(oldPath.count) : $0 }
            }
            return self.entry(top)
        }
    }

    func deleteTrash(id: String) throws {
        try locked {
            guard trashed.contains(where: { $0.item.id == id }) else { throw StubError.notFound(id) }
            trashed.removeAll { $0.item.id == id }
        }
    }

    func emptyTrash() throws {
        locked { trashed.removeAll() }
    }

    @discardableResult
    func purgeTrash(retentionDays: Int) throws -> Int {
        locked {
            let cutoff = nowMs() - Int64(retentionDays) * 86_400_000
            let before = trashed.count
            trashed.removeAll { $0.item.trashedMs < cutoff }
            return before - trashed.count
        }
    }

    /// For tests: pretend an item was trashed `days` ago.
    func backdateTrash(id: String, days: Int) {
        locked {
            if let index = trashed.firstIndex(where: { $0.item.id == id }) {
                trashed[index].item.trashedMs -= Int64(days) * 86_400_000
            }
        }
    }

    // MARK: Notes

    func openNote(_ path: String) throws -> NoteBackend {
        try locked {
            let node = try lookup(path)
            guard node.kind == .note else { throw StubError.invalid("not a note: \(path)") }
            if StubEncryptionState.shared.isLockedNote(node.path) { throw StubEncryptionError.locked }
            return StubNoteBackend(node: node)
        }
    }

    fileprivate final class StubNoteBackend: NoteBackend {
        private let node: Node
        private var undoStack: [(range: NSRange, old: String, new: String)] = []
        private var redoStack: [(range: NSRange, old: String, new: String)] = []

        init(node: Node) {
            self.node = node
        }

        var path: String { locked { node.path } }
        var title: String { locked { node.displayName } }

        func text() -> String { locked { node.text } }

        func replace(start: Int, length: Int, with text: String) throws {
            try locked {
                let ns = node.text as NSString
                guard start >= 0, length >= 0, start + length <= ns.length else {
                    throw StubError.invalid("range \(start), \(length)")
                }
                let range = NSRange(location: start, length: length)
                let old = ns.substring(with: range)
                node.text = ns.replacingCharacters(in: range, with: text)
                undoStack.append((NSRange(location: start, length: (text as NSString).length), old, text))
                redoStack.removeAll()
                node.touch()
            }
        }

        func setText(_ text: String) throws {
            let current: String = locked { node.text }
            try replace(start: 0, length: (current as NSString).length, with: text)
        }

        @discardableResult
        func undo() throws -> Bool {
            locked {
                guard let step = undoStack.popLast() else { return false }
                node.text = (node.text as NSString).replacingCharacters(in: step.range, with: step.old)
                redoStack.append(step)
                node.touch()
                return true
            }
        }

        @discardableResult
        func redo() throws -> Bool {
            locked {
                guard let step = redoStack.popLast() else { return false }
                let range = NSRange(location: step.range.location, length: (step.old as NSString).length)
                node.text = (node.text as NSString).replacingCharacters(in: range, with: step.new)
                undoStack.append(step)
                node.touch()
                return true
            }
        }

        func canUndo() -> Bool { locked { !undoStack.isEmpty } }
        func canRedo() -> Bool { locked { !redoStack.isEmpty } }
        func save() throws {}
        /// The stub has no other devices.
        func takeRemoteEdits() -> [RemoteTextEdit] { [] }
        func hasRemoteEdits() -> Bool { false }
    }

    // MARK: Index and search

    private var noteCount: Int { nodes.values.filter { $0.kind == .note }.count }

    func attachIndex(cacheDir: String) throws -> IndexState {
        locked { IndexState(indexed: noteCount, total: noteCount, ready: true) }
    }

    func reindex() throws -> IndexState {
        locked { IndexState(indexed: noteCount, total: noteCount, ready: true) }
    }

    func search(_ query: String, limit: Int) throws -> [SearchResult] {
        locked {
            let parsed = StubQuery(query)
            guard !parsed.isEmpty else { return [] }
            var results: [SearchResult] = []
            // A hidden title isn't found by its name either, as in the core.
            for node in nodes.values.sorted(by: { $0.path < $1.path })
            where node.kind != .folder && !StubEncryptionState.shared.hidesTitle(node.path) {
                guard parsed.matchesFilters(path: node.path, kind: node.kind, title: node.displayName,
                                            tags: node.kind == .note ? StubMarkdown.tags(node.text) : []) else { continue }
                let haystack = node.displayName + "\n" + (node.kind == .note ? node.text : "")
                guard parsed.matchesText(haystack) else { continue }
                let (snippet, line) = parsed.snippet(title: node.displayName, text: node.kind == .note ? node.text : "")
                results.append(SearchResult(path: node.path, title: node.displayName, kind: node.kind, snippet: snippet, line: line))
                if results.count >= limit { break }
            }
            return results
        }
    }

    func quickSwitch(_ query: String, limit: Int) throws -> [LibraryEntry] {
        locked {
            let q = query.trimmingCharacters(in: .whitespaces).lowercased()
            if q.isEmpty {
                return Array(recents.compactMap { nodes[$0] }.map(entry).prefix(limit))
            }
            let scored = nodes.values.filter { $0.kind != .folder && !StubEncryptionState.shared.hidesTitle($0.path) }.compactMap { node -> (Int, Node)? in
                guard let score = StubLibraryBackend.fuzzyScore(q, node.displayName.lowercased()) else { return nil }
                return (score, node)
            }
            return scored.sorted { $0.0 == $1.0 ? $0.1.path < $1.1.path : $0.0 > $1.0 }
                .prefix(limit).map { entry($0.1) }
        }
    }

    /// A subsequence match; consecutive letters and an early start score higher.
    static func fuzzyScore(_ query: String, _ name: String) -> Int? {
        var score = 0
        var index = name.startIndex
        var previousMatched = false
        for c in query where c != " " {
            guard let found = name[index...].firstIndex(of: c) else { return nil }
            score += found == index && previousMatched ? 8 : 1
            if found == name.startIndex { score += 10 }
            previousMatched = true
            index = name.index(after: found)
        }
        if name.hasPrefix(query) { score += 20 }
        return score
    }

    func markOpened(_ path: String) throws {
        locked {
            let path = normalized(path)
            recents.removeAll { $0 == path }
            recents.insert(path, at: 0)
            if recents.count > 50 { recents.removeLast(recents.count - 50) }
        }
    }

    func recent(limit: Int) throws -> [LibraryEntry] {
        locked { Array(recents.compactMap { nodes[$0] }.map(entry).prefix(limit)) }
    }

    func backlinks(_ path: String) throws -> [Mention] {
        try locked {
            let target = try lookup(path).path
            var result: [Mention] = []
            for node in nodes.values where node.kind == .note && node.path != target {
                let lines = node.text.components(separatedBy: "\n")
                for (link, line) in StubMarkdown.links(node.text) where resolve(link.target, from: node.path) == target {
                    if result.contains(where: { $0.sourcePath == node.path && $0.line == line }) { continue }
                    result.append(Mention(sourcePath: node.path, sourceTitle: node.displayName, line: line,
                                          context: line < lines.count ? lines[line] : ""))
                }
            }
            return result.sorted { ($0.sourceTitle, $0.line) < ($1.sourceTitle, $1.line) }
        }
    }

    func unlinkedMentions(_ path: String) throws -> [Mention] {
        try locked {
            let target = try lookup(path)
            let title = target.displayName
            guard title.count >= 3, title.contains(where: { !$0.isNumber }) else { return [] }
            let pattern = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: title) + "(?![\\p{L}\\p{N}])"
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
            var result: [Mention] = []
            for node in nodes.values where node.kind == .note && node !== target {
                for (number, line) in StubMarkdown.body(node.text).components(separatedBy: "\n").enumerated() {
                    let stripped = line.replacingOccurrences(of: #"\[\[[^\]]*\]\]"#, with: "", options: .regularExpression)
                    let range = NSRange(location: 0, length: (stripped as NSString).length)
                    if regex.firstMatch(in: stripped, range: range) != nil {
                        let offset = node.text.components(separatedBy: "\n").count - StubMarkdown.body(node.text).components(separatedBy: "\n").count
                        result.append(Mention(sourcePath: node.path, sourceTitle: node.displayName, line: number + offset, context: line))
                    }
                }
            }
            return result.sorted { ($0.sourceTitle, $0.line) < ($1.sourceTitle, $1.line) }
        }
    }

    func resolveLink(_ target: String, from path: String) throws -> String? {
        locked { resolve(target, from: path) }
    }

    /// Obsidian's rules: a path from the root, then relative to the note;
    /// otherwise by file name, same folder first, then the shortest path.
    private func resolve(_ rawTarget: String, from source: String) -> String? {
        let target = normalized(rawTarget.trimmingCharacters(in: .whitespaces))
        guard !target.isEmpty else { return nil }
        let candidates = target.lowercased().hasSuffix(".md") ? [target] : [target + ".md", target]
        if target.contains("/") {
            let folder = LibraryPath.parent(source)
            for candidate in candidates {
                for path in [candidate, LibraryPath.join(folder, candidate)] {
                    if let node = nodes.first(where: { $0.key.lowercased() == path.lowercased() })?.value,
                       node.kind != .folder {
                        return node.path
                    }
                }
            }
            return nil
        }
        let wanted = target.lowercased()
        let matches = nodes.values.filter { node in
            switch node.kind {
            case .note: LibraryPath.stem(node.path).lowercased() == wanted || LibraryPath.lastComponent(node.path).lowercased() == wanted
            case .file, .notebook: LibraryPath.lastComponent(node.path).lowercased() == wanted
            case .folder: false
            }
        }
        let folder = LibraryPath.parent(source)
        return matches.sorted { a, b in
            let aSame = LibraryPath.parent(a.path) == folder, bSame = LibraryPath.parent(b.path) == folder
            if aSame != bSame { return aSame }
            if a.path.count != b.path.count { return a.path.count < b.path.count }
            return a.path < b.path
        }.first?.path
    }

    func tags() throws -> [TagInfo] {
        locked {
            var counts: [String: Int] = [:]
            for node in nodes.values where node.kind == .note {
                for tag in StubMarkdown.tags(node.text) { counts[tag, default: 0] += 1 }
            }
            return counts.map { TagInfo(tag: $0.key, count: $0.value) }.sorted { $0.tag < $1.tag }
        }
    }

    func items(withTag tag: String) throws -> [LibraryEntry] {
        locked {
            let wanted = (tag.hasPrefix("#") ? String(tag.dropFirst()) : tag).lowercased()
            return nodes.values.filter { node in
                node.kind == .note && StubMarkdown.tags(node.text).contains { $0 == wanted || $0.hasPrefix(wanted + "/") }
            }.map(entry).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    func renameTag(_ oldTag: String, to newTag: String) throws -> TagOperationResult {
        try replaceTag(oldTag, with: newTag, merge: false)
    }

    func mergeTags(from sourceTag: String, into targetTag: String) throws -> TagOperationResult {
        try replaceTag(sourceTag, with: targetTag, merge: true)
    }

    @discardableResult
    func removeTag(_ tag: String, fromNote path: String) throws -> Bool {
        try locked {
            let source = try validatedTagKey(tag)
            let node = try lookup(path)
            guard node.kind == .note else {
                throw StubError.invalid("tag removal requires a Markdown note")
            }
            let updated = rewriteNoteTags(in: node.text, sourceKey: source, target: nil)
            guard updated != node.text else { return false }
            node.text = updated
            node.touch()
            return true
        }
    }

    func listSavedSearches() throws -> [SavedSearchEntry] {
        locked {
            savedSearches.values.sorted { lhs, rhs in
                lhs.name != rhs.name ? lhs.name < rhs.name : lhs.id < rhs.id
            }
        }
    }

    func saveSearch(_ search: SavedSearchEntry) throws -> SavedSearchEntry {
        try locked {
            var entry = search
            entry.name = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !entry.name.isEmpty else {
                throw StubError.invalid("a saved search needs a name")
            }
            if entry.id.isEmpty {
                entry.id = UUID().uuidString.replacingOccurrences(of: "-", with: "")
            }
            try validateSavedSearchID(entry.id)
            savedSearches[entry.id] = entry
            return entry
        }
    }

    func deleteSavedSearch(id: String) throws {
        try locked {
            try validateSavedSearchID(id)
            savedSearches.removeValue(forKey: id)
        }
    }

    private func validatedTagKey(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        let key = stripped.precomposedStringWithCanonicalMapping.lowercased()
        guard !key.isEmpty else { throw StubError.invalid("a tag must have a name") }
        return key
    }

    private func validatedTargetTag(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = (trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed).precomposedStringWithCanonicalMapping
        guard !stripped.isEmpty,
              !stripped.contains(where: \.isWhitespace),
              !stripped.split(separator: "/", omittingEmptySubsequences: false).contains(where: \.isEmpty) else {
            throw StubError.invalid("invalid destination tag")
        }
        return stripped
    }

    private func replaceTag(_ oldTag: String, with newTag: String, merge: Bool) throws -> TagOperationResult {
        try locked {
            let source = try validatedTagKey(oldTag)
            let target = try validatedTargetTag(newTag)
            let targetKey = target.lowercased()
            if targetKey.hasPrefix(source + "/") {
                throw StubError.invalid("cannot move a tag into its own subtree")
            }
            let cleanOld = oldTag.trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            if cleanOld == target || (merge && source == targetKey) {
                return TagOperationResult(changedNotes: 0, skippedLockedNotes: 0)
            }
            var changed = 0
            for node in nodes.values where node.kind == .note {
                let updated = rewriteNoteTags(in: node.text, sourceKey: source, target: target)
                if updated != node.text {
                    node.text = updated
                    node.touch()
                    changed += 1
                }
            }
            return TagOperationResult(changedNotes: changed, skippedLockedNotes: 0)
        }
    }

    private func rewriteNoteTags(in text: String, sourceKey: String, target: String?) -> String {
        func mapTag(_ raw: String) -> String? {
            let hasHash = raw.hasPrefix("#")
            let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            let key = name.precomposedStringWithCanonicalMapping.lowercased()
            let suffix: String
            if key == sourceKey {
                suffix = ""
            } else if target != nil, key.hasPrefix(sourceKey + "/") {
                let depth = sourceKey.filter { $0 == "/" }.count
                var slashes = 0
                var startIndex = name.endIndex
                for idx in name.indices where name[idx] == "/" {
                    if slashes == depth {
                        startIndex = idx
                        break
                    }
                    slashes += 1
                }
                suffix = String(name[startIndex...])
            } else {
                return nil
            }
            guard let target else { return "" }
            return (hasHash ? "#" : "") + target + suffix
        }

        var result = text
        // 1. Rewrite inline #tags from end to start so UTF-16 ranges stay valid.
        let spans = StubMarkdown.spans(result).filter { $0.kind == .tag }
        if !spans.isEmpty {
            let ns = result as NSString
            let rawTags = spans.map { ns.substring(with: $0.range) }
            let mapped = rawTags.map(mapTag)
            let affected = Set(mapped.compactMap { $0 }.filter { !$0.isEmpty }.map {
                $0.trimmingCharacters(in: CharacterSet(charactersIn: "#")).lowercased()
            })
            var seen = Set<String>()
            var replacements: [(NSRange, String)] = []
            for (index, span) in spans.enumerated() {
                let original = rawTags[index]
                let candidate = mapped[index] ?? original
                let key = candidate.trimmingCharacters(in: CharacterSet(charactersIn: "#")).lowercased()
                let finalValue = (affected.contains(key) && !seen.insert(key).inserted) ? "" : candidate
                if finalValue != original {
                    var range = span.range
                    if finalValue.isEmpty, range.location + range.length < ns.length,
                       ns.character(at: range.location + range.length) == 0x20 {
                        range.length += 1
                    }
                    replacements.append((range, finalValue))
                }
            }
            let mutable = NSMutableString(string: result)
            for (range, replacement) in replacements.reversed() {
                mutable.replaceCharacters(in: range, with: replacement)
            }
            result = mutable as String
        }

        // 2. Rewrite YAML front matter tags property if present.
        if let tagsProp = StubMarkdown.properties(result).first(where: { $0.key == "tags" || $0.key == "tag" }) {
            let original = tagsProp.listValues
            let mapped = original.map(mapTag)
            if mapped.contains(where: { $0 != nil }) {
                let affected = Set(mapped.compactMap { $0 }.filter { !$0.isEmpty }.map {
                    $0.trimmingCharacters(in: CharacterSet(charactersIn: "#")).lowercased()
                })
                var seen = Set<String>()
                var updated: [String] = []
                for (index, item) in original.enumerated() {
                    let candidate = mapped[index] ?? item
                    if candidate.isEmpty { continue }
                    let key = candidate.trimmingCharacters(in: CharacterSet(charactersIn: "#")).lowercased()
                    if affected.contains(key) && !seen.insert(key).inserted { continue }
                    updated.append(candidate)
                }
                let edit = NoteProperties.set(tagsProp.key, to: NoteProperties.list(updated), in: result)
                result = (result as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
            }
        }
        return result
    }

    private func validateSavedSearchID(_ id: String) throws {
        let valid = !id.isEmpty && id.count <= 64 && id.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 48 && scalar.value <= 57) ||
            (scalar.value >= 65 && scalar.value <= 90) ||
            (scalar.value >= 97 && scalar.value <= 122) ||
            scalar.value == 95 || scalar.value == 45
        }
        guard valid else { throw StubError.invalid("invalid saved search id") }
    }

    func preview(of path: String) -> String? {
        locked {
            guard let node = nodes[normalized(path)], node.kind == .note else { return nil }
            return String(StubMarkdown.body(node.text).prefix(400))
        }
    }

    func fileURL(for path: String) -> URL? {
        locked {
            guard let node = nodes[normalized(path)], node.kind == .file || node.kind == .note else { return nil }
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("inkstead-stub", isDirectory: true)
                .appendingPathComponent(LibraryPath.lastComponent(node.path))
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = node.kind == .note ? Data(node.text.utf8) : (node.data ?? Data())
            try? data.write(to: url)
            return url
        }
    }

    // MARK: Markdown

    func markdownSpans(_ text: String) -> [MarkdownSpan] {
        StubMarkdown.spans(text)
    }

    func markdownHTML(_ text: String, notePath: String) -> String {
        StubMarkdown.html(text) { [weak self] target in
            self.flatMap { library in locked { library.resolve(target, from: notePath) } }
        }
    }

    func noteProperties(_ text: String) -> [PropertyEntry] {
        StubMarkdown.properties(text)
    }

    // MARK: Looks and pins (M9)

    private func lookNode(_ path: String, kind: EntryKind?) throws -> Node {
        let node = try lookup(path)
        if let kind, node.kind != kind { throw StubError.invalid(path) }
        return node
    }

    func setFolderColor(_ path: String, color: String?) throws -> LibraryEntry {
        try locked {
            if let color, FolderColor(rawValue: color) == nil { throw StubError.invalid(color) }
            let node = try lookNode(path, kind: .folder)
            node.color = color
            return entry(node)
        }
    }

    func setFolderSymbol(_ path: String, symbol: String?) throws -> LibraryEntry {
        try locked {
            if let symbol, FolderSymbol(rawValue: symbol) == nil { throw StubError.invalid(symbol) }
            let node = try lookNode(path, kind: .folder)
            node.symbol = symbol
            return entry(node)
        }
    }

    func setPinned(_ path: String, pinned: Bool) throws -> LibraryEntry {
        try locked {
            let node = try lookNode(path, kind: nil)
            if pinned, node.pinnedAt == nil {
                node.pinnedAt = max(nowMs(), (nodes.values.compactMap(\.pinnedAt).max() ?? 0) + 1)
            } else if !pinned {
                node.pinnedAt = nil
            }
            return entry(node)
        }
    }

    func pinnedItems() throws -> [LibraryEntry] {
        locked {
            nodes.values.filter { $0.pinnedAt != nil }
                .sorted { ($0.pinnedAt ?? 0) < ($1.pinnedAt ?? 0) }
                .map(entry)
        }
    }

    func setNotebookCover(_ path: String, cover: String?) throws -> LibraryEntry {
        try locked {
            let node = try lookNode(path, kind: .notebook)
            node.cover = cover
            return entry(node)
        }
    }

    func setNotebookCoverImage(_ path: String, data: Data, ext: String) throws -> LibraryEntry {
        try locked {
            let node = try lookNode(path, kind: .notebook)
            node.data = data
            node.cover = "image:assets/cover.\(ext.isEmpty ? "jpg" : ext)"
            return entry(node)
        }
    }

    func notebookCover(_ path: String, widthPx: Int) -> Data? {
        locked {
            guard let node = nodes[normalized(path)], node.kind == .notebook else { return nil }
            switch NotebookCover(node.cover) {
            case .image: return node.data
            case .builtin(let id): return StubCovers.png(color: StubCovers.covers.first { $0.id == id }?.color, widthPx: widthPx)
            case .firstPage: return StubCovers.png(color: "#FFFFFF", widthPx: widthPx)
            case nil: return nil
            }
        }
    }

    func builtinCovers() -> [BuiltinCoverInfo] { StubCovers.covers }

    func builtinCoverPNG(_ id: String, widthPx: Int) -> Data? {
        StubCovers.png(color: StubCovers.covers.first { $0.id == id }?.color, widthPx: widthPx)
    }
}

/// The query syntax of ORG-10, as far as the stub needs it: words (AND),
/// "phrases", OR, -word, tag:, path:, kind: and title:.
struct StubQuery {
    var alternatives: [[String]] = []
    var excluded: [String] = []
    var tags: [String] = []
    var paths: [String] = []
    var kinds: [EntryKind] = []
    var titleWords: [String] = []

    init(_ query: String) {
        var current: [String] = []
        for token in StubQuery.tokens(query) {
            let lower = token.lowercased()
            if token == "OR" {
                alternatives.append(current)
                current = []
            } else if lower.hasPrefix("tag:") {
                let tag = String(lower.dropFirst(4))
                tags.append(tag.hasPrefix("#") ? String(tag.dropFirst()) : tag)
            } else if lower.hasPrefix("path:") {
                paths.append(String(token.dropFirst(5)))
            } else if lower.hasPrefix("kind:") {
                switch lower.dropFirst(5) {
                case "note", "md": kinds.append(.note)
                case "notebook", "ink": kinds.append(.notebook)
                case "file": kinds.append(.file)
                default: current.append(lower)
                }
            } else if lower.hasPrefix("title:") {
                titleWords.append(String(lower.dropFirst(6)))
            } else if token.hasPrefix("-"), token.count > 1 {
                excluded.append(String(lower.dropFirst()))
            } else if !lower.isEmpty {
                current.append(lower)
            }
        }
        alternatives.append(current)
        alternatives.removeAll { $0.isEmpty }
    }

    var isEmpty: Bool {
        alternatives.isEmpty && tags.isEmpty && paths.isEmpty && kinds.isEmpty && titleWords.isEmpty
    }

    /// Splits on spaces, keeping "quoted phrases" together.
    static func tokens(_ query: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var quoted = false
        for c in query {
            if c == "\"" {
                if quoted { tokens.append(current); current = "" }
                quoted.toggle()
            } else if c == " ", !quoted {
                if !current.isEmpty { tokens.append(current) }
                current = ""
            } else {
                current.append(c)
            }
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens
    }

    func matchesFilters(path: String, kind: EntryKind, title: String, tags itemTags: Set<String>) -> Bool {
        if !kinds.isEmpty, !kinds.contains(kind) { return false }
        for folder in paths where !path.lowercased().hasPrefix(folder.lowercased() + "/") { return false }
        for tag in tags where !itemTags.contains(where: { $0 == tag || $0.hasPrefix(tag + "/") }) { return false }
        for word in titleWords where !title.lowercased().contains(word) { return false }
        return true
    }

    func matchesText(_ text: String) -> Bool {
        let haystack = text.lowercased()
        if excluded.contains(where: { haystack.contains($0) }) { return false }
        if alternatives.isEmpty { return true }
        return alternatives.contains { words in
            words.allSatisfy { word in
                word.hasSuffix("*") ? haystack.contains(word.dropLast()) : haystack.contains(word)
            }
        }
    }

    /// The first line holding a search word, with the word marked.
    func snippet(title: String, text: String) -> (String, Int) {
        let words = alternatives.flatMap { $0 }.map { $0.hasSuffix("*") ? String($0.dropLast()) : $0 } + titleWords
        for (number, line) in text.components(separatedBy: "\n").enumerated() {
            for word in words {
                if let range = line.range(of: word, options: .caseInsensitive) {
                    let marked = "\(line[..<range.lowerBound])\u{2}\(line[range])\u{3}\(line[range.upperBound...])"
                    return (String(marked.prefix(160)), number)
                }
            }
        }
        for word in words {
            if let range = title.range(of: word, options: .caseInsensitive) {
                return ("\(title[..<range.lowerBound])\u{2}\(title[range])\u{3}\(title[range.upperBound...])", 0)
            }
        }
        return (String(text.prefix(120)), 0)
    }
}

/// The built-in covers as the stub fakes them: plain color.
enum StubCovers {
    static let covers = BuiltinCoverInfo.known

    static func png(color: String?, widthPx: Int) -> Data? {
        guard let color, let rgb = UInt32(color.dropFirst(), radix: 16) else { return nil }
        let size = CGSize(width: max(1, widthPx), height: max(1, widthPx * 4 / 3))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).pngData { context in
            UIColor(rgb: rgb).setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }
}
