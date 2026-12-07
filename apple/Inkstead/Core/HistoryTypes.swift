// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// App-side types for version history per note (M8, ORG-12). Like
// MathTypes.swift they mirror the UniFFI records under their own names, so
// the app builds the same way with the real core and with the stub.
// CoreAdapter+History.swift converts; StubHistory.swift fakes.

/// Why a version was saved.
enum NoteVersionReason: Hashable {
    /// The note as it was when version history first saw it.
    case first
    /// After a stretch of editing, or when the note was closed.
    case edited
    /// Just before a restore, a large paste or delete, or a change made
    /// outside Inkstead.
    case beforeChange
    /// Right after an older version was restored.
    case restored
    /// The file was changed outside Inkstead.
    case external
}

/// One saved version of a note.
struct NoteVersionInfo: Identifiable, Hashable {
    let id: String
    var timeMs: Int64
    /// The device's sync name; empty when it had none.
    var deviceName: String
    var thisDevice: Bool
    var reason: NoteVersionReason
    var name: String?
    var restoredFromMs: Int64?
    /// Length in UTF-16 code units.
    var length: Int
    /// What the version is of, in a notebook or document.
    var part: VersionPart = .note

    var time: Date { Date(timeIntervalSince1970: Double(timeMs) / 1000) }
    var restoredFrom: Date? { restoredFromMs.map { Date(timeIntervalSince1970: Double($0) / 1000) } }
}

/// What a version is of: a note, a page of a notebook (or the ink on a PDF
/// page), or the annotations of a PDF or EPUB.
enum VersionPart: Hashable {
    case note
    /// `number` is the page's position, from 0.
    case page(id: String, number: Int?)
    case annotations

    var pageID: String? {
        if case .page(let id, _) = self { id } else { nil }
    }
}

/// A run of text in a word diff.
struct VersionDiffSpan: Hashable {
    enum Kind: Hashable { case same, added, removed }
    var kind: Kind
    var text: String
}

/// Version history of the library. Implemented by the core adapter and by
/// the stub; reach it through `LibraryBackend.history`. Every method may be
/// called from a background thread.
protocol HistoryBackend: AnyObject {
    /// Newest first.
    func noteVersions(_ path: String) throws -> [NoteVersionInfo]
    func versionText(_ path: String, version: String) throws -> String
    /// What changed against the version before it, word by word.
    func versionChanges(_ path: String, version: String) throws -> [VersionDiffSpan]
    /// A normal edit that syncs and can be undone; an open editor takes the
    /// note's text again afterwards.
    func restoreVersion(_ path: String, version: String) throws
    /// Creates a new Markdown note next to `path` holding the text of `version`.
    func copyVersion(_ path: String, version: String) throws -> LibraryEntry
    /// Creates a new notebook next to the notebook at `path`, copying its live
    /// pages with `pageID` set to `version`.
    func copyNotebookVersion(_ path: String, pageID: String, version: String) throws -> LibraryEntry
    /// An empty name clears it. Named versions are never pruned.
    func nameVersion(_ path: String, version: String, name: String) throws
    /// Call when a note is closed. True when a version was saved.
    @discardableResult func checkpointNote(_ path: String) throws -> Bool
}

extension LibraryBackend {
    /// Version history of this library. Both the core adapter and the stub have it.
    var history: HistoryBackend? { self as? HistoryBackend }
}

/// The versions grouped by day for the timeline, newest day first.
struct VersionDay: Identifiable, Hashable {
    var day: Date
    var versions: [NoteVersionInfo]
    var id: Date { day }

    static func group(_ versions: [NoteVersionInfo], calendar: Calendar = .current) -> [VersionDay] {
        var days: [VersionDay] = []
        for version in versions.sorted(by: { $0.timeMs > $1.timeMs }) {
            let day = calendar.startOfDay(for: version.time)
            if days.last?.day == day {
                days[days.count - 1].versions.append(version)
            } else {
                days.append(VersionDay(day: day, versions: [version]))
            }
        }
        return days
    }
}

// MARK: - Notebooks and documents

/// Version history of a notebook: each page keeps its own versions. The
/// core notebook adapter has it; reach it through `NotebookBackend.history`.
protocol NotebookHistoryBackend: AnyObject {
    /// The versions of all pages, newest first.
    func pageVersions() throws -> [NoteVersionInfo]
    /// A PNG of the page as it was, `scale` pixels per point. With
    /// `changes`, strokes added since the version before are green and
    /// removed ones red.
    func pageVersionPNG(pageID: String, version: String, scale: Float, changes: Bool) throws -> Data
    /// A normal edit that syncs; an open page gets it from `takeRemoteChange`.
    func restorePageVersion(pageID: String, version: String) throws
    func namePageVersion(pageID: String, version: String, name: String) throws
    /// Call when the notebook is closed. True when a version was saved.
    @discardableResult func checkpointPages() throws -> Bool
}

extension NotebookBackend {
    var history: NotebookHistoryBackend? { self as? NotebookHistoryBackend }
}

/// Version history of a PDF or EPUB: its annotations and the ink on its
/// pages. `close()` saves the last versions.
protocol DocumentHistoryBackend: AnyObject {
    /// Annotation and ink versions, newest first.
    func versions() throws -> [NoteVersionInfo]
    /// The annotations as Markdown text.
    func annotationsVersionText(_ version: String) throws -> String
    func annotationsVersionChanges(_ version: String) throws -> [VersionDiffSpan]
    /// The ink of a page as it was, on its PDF page.
    func pageVersionPNG(pageID: String, version: String, scale: Float, changes: Bool) throws -> Data
    /// `pageID` nil restores the annotations.
    func restoreVersion(pageID: String?, version: String) throws
    func nameVersion(pageID: String?, version: String, name: String) throws
}

extension DocumentBackend {
    var history: DocumentHistoryBackend? { self as? DocumentHistoryBackend }
}

/// What the preview of a version shows.
enum VersionContent {
    case text(String)
    case changes([VersionDiffSpan])
    /// A page, PNG.
    case image(Data)
}

/// What a version history sheet is about.
enum VersionSourceKind {
    case note, notebook, document
}

/// The versions one history sheet shows, with their previews and actions.
/// Every method may be called from a background thread.
protocol VersionSource: AnyObject {
    var kind: VersionSourceKind { get }
    var canCopy: Bool { get }
    func versions() throws -> [NoteVersionInfo]
    func content(of version: NoteVersionInfo, changes: Bool) throws -> VersionContent
    func restore(_ version: NoteVersionInfo) throws
    func copy(_ version: NoteVersionInfo) throws -> LibraryEntry
    func name(_ version: NoteVersionInfo, as name: String) throws
}

extension VersionSource {
    var canCopy: Bool { false }
    func copy(_ version: NoteVersionInfo) throws -> LibraryEntry {
        throw CocoaError(.featureUnsupported)
    }
}

/// Pixels per point of page previews.
private let previewScale: Float = 2

/// The versions of a note.
final class NoteVersionSource: VersionSource {
    let history: HistoryBackend
    let path: String

    init?(library: LibraryBackend, path: String) {
        guard let history = library.history else { return nil }
        self.history = history
        self.path = path
    }

    var kind: VersionSourceKind { .note }
    var canCopy: Bool { true }

    func versions() throws -> [NoteVersionInfo] { try history.noteVersions(path) }

    func content(of version: NoteVersionInfo, changes: Bool) throws -> VersionContent {
        changes
            ? .changes(try history.versionChanges(path, version: version.id))
            : .text(try history.versionText(path, version: version.id))
    }

    func restore(_ version: NoteVersionInfo) throws { try history.restoreVersion(path, version: version.id) }

    func copy(_ version: NoteVersionInfo) throws -> LibraryEntry {
        try history.copyVersion(path, version: version.id)
    }

    func name(_ version: NoteVersionInfo, as name: String) throws {
        try history.nameVersion(path, version: version.id, name: name)
    }
}

/// The versions of a notebook's pages.
final class NotebookVersionSource: VersionSource {
    let history: NotebookHistoryBackend
    let libraryHistory: HistoryBackend?
    let path: String?

    init?(notebook: NotebookBackend, library: LibraryBackend? = nil, path: String? = nil) {
        guard let history = notebook.history else { return nil }
        self.history = history
        self.libraryHistory = library?.history
        self.path = path.flatMap { $0.isEmpty ? nil : $0 }
    }

    var kind: VersionSourceKind { .notebook }
    var canCopy: Bool { libraryHistory != nil && path != nil }

    func versions() throws -> [NoteVersionInfo] { try history.pageVersions() }

    func content(of version: NoteVersionInfo, changes: Bool) throws -> VersionContent {
        guard let page = version.part.pageID else { return .text("") }
        return .image(try history.pageVersionPNG(pageID: page, version: version.id, scale: previewScale, changes: changes))
    }

    func restore(_ version: NoteVersionInfo) throws {
        guard let page = version.part.pageID else { return }
        try history.restorePageVersion(pageID: page, version: version.id)
    }

    func copy(_ version: NoteVersionInfo) throws -> LibraryEntry {
        guard let libraryHistory, let path, let page = version.part.pageID else {
            throw CocoaError(.featureUnsupported)
        }
        return try libraryHistory.copyNotebookVersion(path, pageID: page, version: version.id)
    }

    func name(_ version: NoteVersionInfo, as name: String) throws {
        guard let page = version.part.pageID else { return }
        try history.namePageVersion(pageID: page, version: version.id, name: name)
    }
}

/// The versions of a document's annotations and ink.
final class DocumentVersionSource: VersionSource {
    let history: DocumentHistoryBackend

    init?(document: DocumentBackend) {
        guard let history = document.history else { return nil }
        self.history = history
    }

    var kind: VersionSourceKind { .document }

    func versions() throws -> [NoteVersionInfo] { try history.versions() }

    func content(of version: NoteVersionInfo, changes: Bool) throws -> VersionContent {
        if let page = version.part.pageID {
            return .image(try history.pageVersionPNG(pageID: page, version: version.id, scale: previewScale, changes: changes))
        }
        return changes
            ? .changes(try history.annotationsVersionChanges(version.id))
            : .text(try history.annotationsVersionText(version.id))
    }

    func restore(_ version: NoteVersionInfo) throws {
        try history.restoreVersion(pageID: version.part.pageID, version: version.id)
    }

    func name(_ version: NoteVersionInfo, as name: String) throws {
        try history.nameVersion(pageID: version.part.pageID, version: version.id, name: name)
    }
}
