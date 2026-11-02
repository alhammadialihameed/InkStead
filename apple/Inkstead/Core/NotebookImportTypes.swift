// SPDX-License-Identifier: GPL-3.0-or-later

// Import of Goodnotes and Notability notebooks (M8). The core reads the file
// and writes a notebook, or PDFs with their ink; the stub has no importer, so
// the files are copied as they are.

import Foundation

/// Something the core could not take over, or not exactly. `code` is one of
/// the codes in `docs/formats/goodnotes-notability.md`.
struct NotebookImportIssue: Equatable {
    let code: String
    let count: Int
    /// Pages from 1; empty for the notebook as a whole.
    let pages: [Int]
}

struct NotebookImportReport: Equatable {
    /// `goodnotes` or `notability`.
    let format: String
    let title: String
    /// A notebook for the pages on paper, a PDF for pages written on one.
    let items: [LibraryEntry]
    let pages: Int
    let strokes: Int
    let images: Int
    let texts: Int
    let issues: [NotebookImportIssue]
}

protocol NotebookImporter: AnyObject {
    func importNotebook(at sourcePath: String, into parent: String) throws -> NotebookImportReport
}

extension LibraryBackend {
    /// The notebook importer, when this backend has one.
    var notebookImporter: NotebookImporter? { self as? NotebookImporter }
}

enum NotebookFileTypes {
    static let extensions: Set<String> = ["goodnotes", "note"]

    static func isNotebook(_ url: URL) -> Bool {
        extensions.contains(url.pathExtension.lowercased())
    }
}
