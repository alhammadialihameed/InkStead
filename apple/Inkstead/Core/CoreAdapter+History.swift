// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the version history API of the UniFFI module `InksteadCore` to
// HistoryTypes.swift (ORG-12). Compiled only when the core is linked.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

extension NoteVersionInfo {
    init(_ v: NoteVersion) {
        let reason: NoteVersionReason = switch v.reason {
        case .first: .first
        case .edited: .edited
        case .beforeChange: .beforeChange
        case .restored: .restored
        case .external: .external
        }
        self.init(
            id: v.id, timeMs: v.timeMs, deviceName: v.deviceName, thisDevice: v.thisDevice, reason: reason,
            name: v.name, restoredFromMs: v.restoredFromMs, length: Int(v.length)
        )
    }
}

extension NoteVersionInfo {
    /// A page version; `pageID` nil is a version of a document's annotations.
    init(_ v: PageVersion) {
        self.init(v.version)
        if let page = v.pageId {
            part = .page(id: page, number: v.page.map(Int.init))
        } else {
            part = .annotations
        }
    }
}

private func spans(_ list: [DiffSpan]) -> [VersionDiffSpan] {
    list.map { span in
        let kind: VersionDiffSpan.Kind = switch span.kind {
        case .same: .same
        case .added: .added
        case .removed: .removed
        }
        return VersionDiffSpan(kind: kind, text: span.text)
    }
}

extension CoreNotebookBackend: NotebookHistoryBackend {
    func pageVersions() throws -> [NoteVersionInfo] {
        try notebook.pageVersions().map(NoteVersionInfo.init)
    }

    func pageVersionPNG(pageID: String, version: String, scale: Float, changes: Bool) throws -> Data {
        try notebook.pageVersionPng(pageId: pageID, version: version, scale: scale, changes: changes)
    }

    func restorePageVersion(pageID: String, version: String) throws {
        try notebook.restorePageVersion(pageId: pageID, version: version)
    }

    func namePageVersion(pageID: String, version: String, name: String) throws {
        try notebook.namePageVersion(pageId: pageID, version: version, name: name)
    }

    func checkpointPages() throws -> Bool {
        try notebook.checkpointPages()
    }
}

extension CoreDocumentBackend: DocumentHistoryBackend {
    func versions() throws -> [NoteVersionInfo] {
        try document.versions().map(NoteVersionInfo.init)
    }

    func annotationsVersionText(_ version: String) throws -> String {
        try document.annotationsVersionText(version: version)
    }

    func annotationsVersionChanges(_ version: String) throws -> [VersionDiffSpan] {
        spans(try document.annotationsVersionChanges(version: version))
    }

    func pageVersionPNG(pageID: String, version: String, scale: Float, changes: Bool) throws -> Data {
        try document.pageVersionPng(pageId: pageID, version: version, scale: scale, changes: changes)
    }

    func restoreVersion(pageID: String?, version: String) throws {
        try document.restoreVersion(pageId: pageID, version: version)
    }

    func nameVersion(pageID: String?, version: String, name: String) throws {
        try document.nameVersion(pageId: pageID, version: version, name: name)
    }
}

extension CoreLibraryBackend: HistoryBackend {
    func noteVersions(_ path: String) throws -> [NoteVersionInfo] {
        try library.noteVersions(path: path).map(NoteVersionInfo.init)
    }

    func versionText(_ path: String, version: String) throws -> String {
        try library.versionText(path: path, version: version)
    }

    func versionChanges(_ path: String, version: String) throws -> [VersionDiffSpan] {
        spans(try library.versionChanges(path: path, version: version))
    }

    func restoreVersion(_ path: String, version: String) throws {
        try library.restoreVersion(path: path, version: version)
    }

    func copyVersion(_ path: String, version: String) throws -> LibraryEntry {
        LibraryEntry(try library.copyVersion(path: path, version: version))
    }

    func copyNotebookVersion(_ path: String, pageID: String, version: String) throws -> LibraryEntry {
        LibraryEntry(try library.copyNotebookVersion(path: path, pageId: pageID, version: version))
    }

    func nameVersion(_ path: String, version: String, name: String) throws {
        try library.nameVersion(path: path, version: version, name: name)
    }

    func checkpointNote(_ path: String) throws -> Bool {
        try library.checkpointNote(path: path)
    }
}
#endif
