// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// App-side types for the library, Markdown and search API of the core (M2).
// They mirror the UniFFI records (LibraryItem, SortOrder, TrashEntry, MdSpan,
// NoteProperty, IndexStatus, SearchHit, LinkRef, TagCount) under their own
// names, like InkTypes.swift does for ink. Only CoreAdapter.swift converts.
//
// Items are addressed by their path relative to the library root, with `/`
// separators and NFC-normalized; "" is the root.

enum EntryKind: String, Codable, Hashable, CaseIterable {
    case folder, notebook, note, file
}

/// One item in a folder listing.
struct LibraryEntry: Identifiable, Hashable {
    var path: String
    /// Display name: the file stem for notes, the title for notebooks.
    var name: String
    var kind: EntryKind
    var parent: String
    var modifiedMs: Int64
    var createdMs: Int64
    var size: UInt64
    /// Folders only.
    var childCount: Int
    /// Notebooks only, for opening them with `openNotebook(id:)`.
    var notebookID: String?
    /// An encrypted note or folder (M8, SYN-23).
    var encrypted = false
    /// M9: a folder's color and symbol, by the core's names.
    var color: String?
    var symbol: String?
    /// M9: a notebook's cover (`page`, `builtin:<id>`, `image:...`).
    var cover: String?
    /// M9: pinned to the top of its folder and to Pinned.
    var pinned = false
    /// M9: a locked notebook (PAG-25), encrypted too. Opening it asks for
    /// Face ID or the passcode; see `LibraryStore.open`.
    var locked = false
    /// M9: a locked notebook that may not open now, while titles of locked
    /// notebooks are hidden (the core decides): show `shownName`.
    var titleHidden = false

    /// The name to show: "Locked notebook" while the title is hidden.
    var shownName: String { titleHidden ? EL.tr("Locked notebook") : name }

    var id: String { path }
    var modified: Date { Date(timeIntervalSince1970: Double(modifiedMs) / 1000) }
    var created: Date { Date(timeIntervalSince1970: Double(createdMs) / 1000) }

    /// The last path component, with its extension.
    var fileName: String { LibraryPath.lastComponent(path) }

    /// Lowercased extension of the file name, "" for none.
    var fileExtension: String {
        let name = fileName
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return "" }
        return name[name.index(after: dot)...].lowercased()
    }

    var isImage: Bool { ["png", "jpg", "jpeg", "gif", "heic", "webp", "bmp", "svg", "avif"].contains(fileExtension) }

    /// The notebook for the M1 editor.
    var notebookItem: NotebookItem? {
        guard kind == .notebook, let notebookID else { return nil }
        return NotebookItem(id: notebookID, title: name, kind: "ink", modified: modified)
    }
}

enum SortKey: String, Codable, Hashable, CaseIterable, Identifiable {
    case name, modified, created, size, kind
    var id: String { rawValue }
}

/// How a folder is sorted (ORG-04).
struct SortSpec: Codable, Hashable {
    var key: SortKey = .name
    var ascending = true
    var foldersFirst = true
}

/// An item in the trash (ORG-05).
struct TrashItem: Identifiable, Hashable {
    let id: String
    var name: String
    var kind: EntryKind
    /// The folder it came from, relative to the library root.
    var originalParent: String
    var trashedMs: Int64
    var daysLeft: Int
    var locked = false

    var trashed: Date { Date(timeIntervalSince1970: Double(trashedMs) / 1000) }
}

enum MarkdownSpanKind: String, Hashable, CaseIterable {
    case heading, bold, italic, strike, highlight, inlineCode, codeBlock, quote, listMarker
    case taskOpen, taskDone, link, wikilink, embed, tag, url, frontMatter, rule, table, math, comment
    /// Markers that fade in live preview: `#`, `**`, `[[`, `]]`, backticks, `>`.
    case syntax
    /// M6: a callout's `[!type]` line, a `$$` block, a Mermaid fence, a code
    /// fence's language, a fenced div line, a column break, a slide break
    /// (`---` between slides), speaker notes and a task field (`📅 2026-10-30`).
    case callout, mathBlock, mermaid, codeLang, div, columnBreak, slideBreak, speakerNote, taskField
}

/// A styled range of Markdown source, in UTF-16 offsets.
struct MarkdownSpan: Hashable {
    var start: Int
    var end: Int
    var kind: MarkdownSpanKind
    /// Heading level or list depth, otherwise 0.
    var level: Int

    var range: NSRange { NSRange(location: start, length: max(0, end - start)) }
}

/// One YAML front matter property. Lists come as JSON text.
struct PropertyEntry: Hashable, Identifiable {
    var key: String
    var value: String
    var id: String { key }

    /// The value for display: a JSON list becomes "a, b, c".
    var displayValue: String {
        guard value.hasPrefix("["), let data = value.data(using: .utf8),
              let list = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return value }
        return list.map { "\($0)" }.joined(separator: ", ")
    }

    /// List values (or the one scalar) as strings.
    var listValues: [String] {
        guard value.hasPrefix("["), let data = value.data(using: .utf8),
              let list = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
            return value.isEmpty ? [] : [value]
        }
        return list.map { "\($0)" }
    }
}

extension LibraryBackend {
    func indexStatus() -> IndexState? { nil }
}

struct IndexState: Equatable {
    var indexed: Int
    var total: Int
    var ready: Bool

    static let empty = IndexState(indexed: 0, total: 0, ready: false)

    var fraction: Double { total == 0 ? (ready ? 1 : 0) : min(1, Double(indexed) / Double(total)) }
}

/// One search hit. The snippet wraps each match in U+0002 ... U+0003.
struct SearchResult: Hashable, Identifiable {
    var path: String
    var title: String
    var kind: EntryKind
    var snippet: String
    var line: Int

    var id: String { "\(path)#\(line)#\(snippet.hashValue)" }
}

/// A place in a note that links to or mentions another note.
struct Mention: Hashable, Identifiable {
    var sourcePath: String
    var sourceTitle: String
    var line: Int
    /// The line's text.
    var context: String

    var id: String { "\(sourcePath)#\(line)" }
}

struct TagInfo: Hashable, Identifiable {
    /// Without `#`, nested with `/`: "course/biology".
    var tag: String
    var count: Int
    var id: String { tag }
}

/// Result of renaming or merging a tag across accessible Markdown notes.
struct TagOperationResult: Hashable {
    var changedNotes: Int
    /// Every locked note is counted because its tags cannot be checked.
    var skippedLockedNotes: Int
}

/// A saved search (smart folder) persisted in the library settings CRDT.
struct SavedSearchEntry: Identifiable, Hashable {
    /// Empty when creating a search; keep the assigned id when updating it.
    var id: String
    var name: String
    var query: String
    var folder: String?
    var tag: String?
    var kind: String?
}

// MARK: - Backends

/// The library API of M2. Every method may be called from a background thread.
protocol FolderBackend: AnyObject {
    func listFolder(_ path: String, sort: SortSpec) throws -> [LibraryEntry]
    func item(_ path: String) throws -> LibraryEntry
    func createFolder(in parent: String, name: String) throws -> LibraryEntry
    func createNote(in parent: String, title: String) throws -> LibraryEntry
    func createNotebook(in parent: String, title: String) throws -> LibraryEntry
    /// `newName` is the display name: without `.md` for notes.
    func rename(_ path: String, to newName: String) throws -> LibraryEntry
    /// Renames a note still called `untitled` (or `untitled (2)`, ...) after
    /// its first heading. Nil when the name stays.
    func titleFromHeading(_ path: String, untitled: String) throws -> LibraryEntry?
    func move(_ path: String, to newParent: String) throws -> LibraryEntry
    func importFile(at sourcePath: String, into parent: String) throws -> LibraryEntry

    func trash(_ path: String) throws -> TrashItem
    func listTrash() throws -> [TrashItem]
    func restoreTrash(id: String) throws -> LibraryEntry
    func deleteTrash(id: String) throws
    func emptyTrash() throws
    @discardableResult func purgeTrash(retentionDays: Int) throws -> Int

    func openNote(_ path: String) throws -> NoteBackend

    func attachIndex(cacheDir: String) throws -> IndexState
    func reindex() throws -> IndexState
    /// The progress of a running reindex, read while it runs (flow 11).
    func indexStatus() -> IndexState?
    func search(_ query: String, limit: Int) throws -> [SearchResult]
    func quickSwitch(_ query: String, limit: Int) throws -> [LibraryEntry]
    func markOpened(_ path: String) throws
    func recent(limit: Int) throws -> [LibraryEntry]
    func backlinks(_ path: String) throws -> [Mention]
    func unlinkedMentions(_ path: String) throws -> [Mention]
    func resolveLink(_ target: String, from path: String) throws -> String?
    func tags() throws -> [TagInfo]
    func items(withTag tag: String) throws -> [LibraryEntry]
    func renameTag(_ oldTag: String, to newTag: String) throws -> TagOperationResult
    func mergeTags(from sourceTag: String, into targetTag: String) throws -> TagOperationResult
    @discardableResult func removeTag(_ tag: String, fromNote path: String) throws -> Bool
    func listSavedSearches() throws -> [SavedSearchEntry]
    func saveSearch(_ search: SavedSearchEntry) throws -> SavedSearchEntry
    func deleteSavedSearch(id: String) throws

    /// The first lines of a note's text, for its tile. Nil for other kinds.
    func preview(of path: String) -> String?
    /// A file URL for viewing an item outside the app's editors (Quick Look).
    func fileURL(for path: String) -> URL?

    func markdownSpans(_ text: String) -> [MarkdownSpan]
    /// The reading view body for a note: HTML without the `<html>` wrapper.
    func markdownHTML(_ text: String, notePath: String) -> String
    func noteProperties(_ text: String) -> [PropertyEntry]
}

/// An open Markdown note. Offsets are UTF-16, like NSRange.
protocol NoteBackend: AnyObject {
    var retiredByLock: Bool { get }
    var path: String { get }
    var title: String { get }
    func text() -> String
    /// Replaces `length` characters at `start`; one undo step.
    func replace(start: Int, length: Int, with text: String) throws
    func setText(_ text: String) throws
    /// Replaces the whole text with each changed part edited on its own: one
    /// undo step, text in between untouched, and the text from before kept
    /// as a version. For "Update the note" (DOC-16).
    func setTextInParts(_ text: String) throws
    @discardableResult func undo() throws -> Bool
    @discardableResult func redo() throws -> Bool
    func canUndo() -> Bool
    func canRedo() -> Bool
    func save() throws
    /// Edits other devices made since the last call, to apply in order (M2b).
    func takeRemoteEdits() -> [RemoteTextEdit]
    /// Edits from other devices are waiting for `takeRemoteEdits`. Asking takes nothing.
    func hasRemoteEdits() -> Bool
}

extension NoteBackend {
    var retiredByLock: Bool { false }

    /// Backends without part edits (the stubs): one whole-text replace.
    func setTextInParts(_ text: String) throws {
        try setText(text)
    }
}

// MARK: - Paths

/// Helpers for library paths ("Courses/Biology/Cells.md").
enum LibraryPath {
    static func lastComponent(_ path: String) -> String {
        guard let slash = path.lastIndex(of: "/") else { return path }
        return String(path[path.index(after: slash)...])
    }

    static func parent(_ path: String) -> String {
        guard let slash = path.lastIndex(of: "/") else { return "" }
        return String(path[..<slash])
    }

    static func join(_ parent: String, _ name: String) -> String {
        parent.isEmpty ? name : parent + "/" + name
    }

    /// "", "A", "A/B" for "A/B": the root and every folder on the way.
    static func ancestors(_ path: String) -> [String] {
        guard !path.isEmpty else { return [""] }
        var result = [""]
        var current = ""
        for part in path.split(separator: "/") {
            current = join(current, String(part))
            result.append(current)
        }
        return result
    }

    /// True when `path` is `folder` or lies inside it.
    static func isInside(_ path: String, folder: String) -> Bool {
        folder.isEmpty || path == folder || path.hasPrefix(folder + "/")
    }

    /// The file stem: "Cells" for "Courses/Cells.md", and for an encrypted
    /// note's "Courses/Cells.md.age".
    static func stem(_ path: String) -> String {
        let name = lastComponent(path)
        if name.lowercased().hasSuffix(".md.age"), name.count > 7 {
            return String(name.dropLast(7))
        }
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return name }
        return String(name[..<dot])
    }
}

extension FolderBackend {
    /// Backends without the core (previews, tests) keep the name.
    func titleFromHeading(_ path: String, untitled: String) throws -> LibraryEntry? { nil }
}
