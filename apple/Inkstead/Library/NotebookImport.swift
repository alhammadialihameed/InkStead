// SPDX-License-Identifier: GPL-3.0-or-later

// Import of Goodnotes (.goodnotes) and Notability (.note) notebooks from the
// library's Import button (M8). The core does the work; this file picks the
// files out of an import and says what came of them.

import Foundation
import UniformTypeIdentifiers

enum NotebookImportL10n {
    static let table = "NotebookImport"

    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: table)
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, arguments: arguments)
    }
}

extension NotebookFileTypes {
    /// For the file picker. The system knows these types when Goodnotes or
    /// Notability is installed; otherwise they are matched by extension.
    static var pickerTypes: [UTType] {
        extensions.compactMap { UTType(filenameExtension: $0, conformingTo: .data) }
    }
}

extension NotebookImportReport {
    /// What was imported and what was not, one line each.
    var summary: String {
        var lines = [NotebookImportL10n.format("“%@”: %lld pages, %lld strokes", title, pages, strokes)]
        for issue in issues {
            let key: String
            switch issue.code {
            case "shape-as-ink": key = "Shapes turned into lines: %lld"
            case "shape-fill": key = "Shape fills left out: %lld"
            case "unknown-element": key = "Items that could not be read: %lld"
            case "unreadable-stroke": key = "Strokes that could not be read: %lld"
            case "image-format": key = "Pictures in a format Inkstead cannot show: %lld"
            case "missing-attachment": key = "Pictures or PDFs missing from the file: %lld"
            case "audio": key = "Recordings not imported: %lld"
            case "text-style": key = "Text boxes with simpler formatting: %lld"
            case "template": key = "Colored papers made white: %lld"
            case "pdf-split": key = "Pages written on a PDF, now in that PDF: %lld"
            case "pdf-page-repeated": key = "Pages on the same PDF page, put together: %lld"
            default: key = "Other things not imported: %lld"
            }
            var line = NotebookImportL10n.format(key, issue.count)
            if !issue.pages.isEmpty {
                let pages = issue.pages.map(String.init).joined(separator: ", ")
                line += " " + NotebookImportL10n.format("(pages %@)", pages)
            }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }
}

extension LibraryStore {
    /// Imports notebooks from other apps into `folder`. Without an importer
    /// (the stub) they are copied as files.
    func importNotebooks(_ urls: [URL], into folder: String) {
        guard let importer = backend?.notebookImporter else {
            importFiles(urls, into: folder)
            return
        }
        Task { @MainActor in
            var reports: [NotebookImportReport] = []
            var failed: [String] = []
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                let path = url.path(percentEncoded: false)
                do {
                    let report = try await Task.detached(priority: .userInitiated) {
                        try importer.importNotebook(at: path, into: folder)
                    }.value
                    reports.append(report)
                } catch {
                    failed.append(url.lastPathComponent)
                }
                if scoped { url.stopAccessingSecurityScopedResource() }
            }
            changed()
            if !failed.isEmpty {
                errorMessage = NotebookImportL10n.format("These notebooks could not be imported: %@", failed.joined(separator: ", "))
            }
            if !reports.isEmpty {
                notebookImportSummary = reports.map(\.summary).joined(separator: "\n\n")
            }
        }
    }
}
