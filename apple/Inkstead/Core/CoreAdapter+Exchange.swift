// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts export and import of the UniFFI module `InksteadCore` (M8) to
// ExchangeTypes.swift. Compiled only when the core is linked.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

private extension InksteadCore.ExportFormat {
    init(_ format: ExportFormat) {
        switch format {
        case .pdf: self = .pdf
        case .png: self = .png
        case .markdown: self = .markdown
        case .zip: self = .zip
        }
    }
}

extension ImportReport {
    init(_ report: InksteadCore.ImportReport) {
        self.init(
            source: {
                switch report.source {
                case .inkstead: .inkstead
                case .obsidian: .obsidian
                case .folder: .folder
                case .evernote: .evernote
                case .oneNote: .onenote
                }
            }(),
            folder: report.folder,
            notes: Int(report.notes), notebooks: Int(report.notebooks),
            files: Int(report.files), folders: Int(report.folders),
            relinked: Int(report.relinked),
            issues: report.issues.map { issue in
                let kind: ImportIssueKind = switch issue.kind {
                case .unsafePath: .unsafePath
                case .encrypted: .encrypted
                case .unreadable: .unreadable
                case .appSettings: .appSettings
                case .trash: .trash
                case .unresolvedLink: .unresolvedLink
                case .encryptedText: .encryptedText
                case .missingAttachment: .missingAttachment
                case .unsupported: .unsupported
                case .appLink: .appLink
                }
                return ImportIssue(kind: kind, path: issue.path, detail: issue.detail)
            },
            issueCount: Int(report.issueCount),
            unresolvedLinks: Int(report.unresolvedLinks),
            plugins: report.plugins
        )
    }
}

extension CoreLibraryBackend: ExchangeBackend {
    func export(_ path: String, as format: ExportFormat, to destDir: String, dpi: Int, withHistory: Bool) throws -> [String] {
        try library.exportItem(
            path: path, format: InksteadCore.ExportFormat(format), destDir: destDir,
            dpi: UInt32(clamping: max(0, dpi)), withHistory: withHistory
        )
    }

    func exportEncryptedLibrary(to destDir: String, withHistory: Bool, password: String) throws -> String {
        try library.exportEncryptedLibrary(destDir: destDir, withHistory: withHistory, password: password)
    }

    func importArchive(at zipPath: String, into parent: String) throws -> ImportReport {
        try ImportReport(library.importArchive(zipPath: zipPath, parent: parent))
    }

    func importEncryptedArchive(at zipPath: String, into parent: String, password: String) throws -> ImportReport {
        try ImportReport(library.importEncryptedArchive(zipPath: zipPath, parent: parent, password: password))
    }

    func importFolder(at sourcePath: String, into parent: String) throws -> ImportReport {
        try ImportReport(library.importFolder(sourcePath: sourcePath, parent: parent))
    }

    func importAppExport(at path: String, into parent: String) throws -> ImportReport {
        try ImportReport(library.importAppExport(path: path, parent: parent))
    }
}
#endif
