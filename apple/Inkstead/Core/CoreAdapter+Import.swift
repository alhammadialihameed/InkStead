// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the core's notebook import (M8) to NotebookImportTypes.swift.
// Compiled only when the core is linked.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

extension CoreLibraryBackend: NotebookImporter {
    func importNotebook(at sourcePath: String, into parent: String) throws -> NotebookImportReport {
        let r = try library.importNotebook(sourcePath: sourcePath, parent: parent)
        return NotebookImportReport(
            format: r.format,
            title: r.title,
            items: r.items.map(LibraryEntry.init),
            pages: Int(r.pages),
            strokes: Int(r.strokes),
            images: Int(r.images),
            texts: Int(r.texts),
            issues: r.issues.map { NotebookImportIssue(code: $0.code, count: Int($0.count), pages: $0.pages.map { Int($0) }) }
        )
    }
}
#endif
