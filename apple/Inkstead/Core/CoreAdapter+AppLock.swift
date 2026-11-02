// SPDX-License-Identifier: GPL-3.0-or-later

// The core's locked notebooks (M9, PAG-25), adapted to AppLockTypes.swift.
// Compiled only when the core framework is linked; otherwise
// StubEncryption.swift stands in.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

extension CoreLibraryBackend {
    func notebookAccess(_ path: String) -> NotebookAccessKind {
        switch (try? library.notebookAccess(path: path)) ?? .open {
        case .open: .open
        case .authenticate: .authenticate
        case .unlock: .unlock
        }
    }

    func grantNotebook(_ path: String) throws {
        try library.grantNotebook(path: path)
    }

    func lockNotebook(_ path: String) throws -> LibraryEntry {
        try LibraryEntry(library.lockNotebook(path: path))
    }

    func removeNotebookLock(_ path: String) throws -> LibraryEntry {
        try LibraryEntry(library.removeNotebookLock(path: path))
    }

    func lockNotebooks() throws {
        try library.lockNotebooks()
    }

    func setShowLockedTitles(_ show: Bool) throws {
        try library.setShowLockedTitles(show: show)
    }
}
#endif
