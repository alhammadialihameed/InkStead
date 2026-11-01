// SPDX-License-Identifier: GPL-3.0-or-later

// The core's folder looks and pins (M9), adapted to LooksTypes.swift.
// Compiled only when the core framework is linked; the stub library has its
// own in StubLibrary.swift.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

extension CoreLibraryBackend {
    func setFolderColor(_ path: String, color: String?) throws -> LibraryEntry {
        try LibraryEntry(library.setFolderColor(path: path, color: color))
    }

    func setFolderSymbol(_ path: String, symbol: String?) throws -> LibraryEntry {
        try LibraryEntry(library.setFolderSymbol(path: path, symbol: symbol))
    }

    func setPinned(_ path: String, pinned: Bool) throws -> LibraryEntry {
        try LibraryEntry(library.setPinned(path: path, pinned: pinned))
    }

    func pinnedItems() throws -> [LibraryEntry] {
        try library.pinnedItems().map(LibraryEntry.init)
    }

    func setNotebookCover(_ path: String, cover: String?) throws -> LibraryEntry {
        try LibraryEntry(library.setNotebookCover(path: path, cover: cover))
    }

    func setNotebookCoverImage(_ path: String, data: Data, ext: String) throws -> LibraryEntry {
        try LibraryEntry(library.setNotebookCoverImage(path: path, bytes: data, ext: ext))
    }

    func notebookCover(_ path: String, widthPx: Int) -> Data? {
        library.notebookCover(path: path, widthPx: UInt32(clamping: widthPx))
    }

    func builtinCovers() -> [BuiltinCoverInfo] {
        InksteadCore.builtinCovers().map { BuiltinCoverInfo(id: $0.id, name: $0.name, color: $0.color) }
    }

    func builtinCoverPNG(_ id: String, widthPx: Int) -> Data? {
        let png = InksteadCore.builtinCoverPng(id: id, widthPx: UInt32(clamping: widthPx))
        return png.isEmpty ? nil : png
    }
}
#endif
