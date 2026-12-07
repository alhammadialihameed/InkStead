// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// App-side types for export and import (M8, SYN-21, SYN-22, ORG-15, ORG-16).
// They mirror the UniFFI records under their own names; only
// CoreAdapter+Exchange.swift converts.

enum ExportFormat: String, CaseIterable, Identifiable, Hashable {
    case pdf, png, markdown, zip
    var id: String { rawValue }

    /// What a library item of this kind can be exported as, in menu order.
    /// The same rule as the core's `export_formats`.
    static func formats(for kind: EntryKind) -> [ExportFormat] {
        switch kind {
        case .notebook: [.pdf, .png, .markdown]
        case .note: [.pdf, .markdown]
        case .folder: [.zip]
        case .file: []
        }
    }
}

enum ImportSource: Hashable {
    case inkstead, obsidian, folder, evernote, onenote
}

enum ImportIssueKind: Hashable {
    case unsafePath, encrypted, unreadable, appSettings, trash, unresolvedLink
    // From other note apps (ORG-19).
    case encryptedText, missingAttachment, unsupported, appLink
}

struct ImportIssue: Hashable, Identifiable {
    var kind: ImportIssueKind
    /// The entry in the source, or for a link the note it is in.
    var path: String
    /// For a link: its target as written.
    var detail: String
    var id: String { "\(kind)|\(path)|\(detail)" }
}

/// What an import brought in and what it left out (ORG-15 step 7).
struct ImportReport: Hashable, Identifiable {
    var source: ImportSource
    /// Item path of the new folder.
    var folder: String
    var notes: Int
    var notebooks: Int
    var files: Int
    var folders: Int
    var relinked: Int
    /// At most 200; `issueCount` counts them all.
    var issues: [ImportIssue]
    var issueCount: Int
    var unresolvedLinks: Int
    var plugins: [String]
    var id: String { folder }
}

/// Export and import of the M8 core. The library backend conforms when the
/// core has the API (and the stub always does). Calls can take long and run
/// off the main thread.
protocol ExchangeBackend: AnyObject {
    /// Writes the export into `destDir` and returns the files. `path` ""
    /// is the whole library.
    func export(_ path: String, as format: ExportFormat, to destDir: String, dpi: Int, withHistory: Bool) throws -> [String]
    /// Writes a password-encrypted library export and returns its `.zip.age`
    /// path. An empty password throws `Locked`.
    func exportEncryptedLibrary(to destDir: String, withHistory: Bool, password: String) throws -> String
    func importArchive(at zipPath: String, into parent: String) throws -> ImportReport
    /// Imports a passphrase-encrypted `.zip.age` archive into `parent`.
    func importEncryptedArchive(at zipPath: String, into parent: String, password: String) throws -> ImportReport
    func importFolder(at sourcePath: String, into parent: String) throws -> ImportReport
    /// An Evernote notebook (`.enex`) or a OneNote page saved as a web page
    /// (`.mht`) as a new folder of notes (ORG-19).
    func importAppExport(at path: String, into parent: String) throws -> ImportReport
}

/// Pure helpers for encrypted `.zip.age` library exports and imports.
enum EncryptedArchiveHelper {
    static func isEncryptedArchive(_ url: URL) -> Bool {
        url.lastPathComponent.lowercased().hasSuffix(".zip.age")
    }

    enum ValidationError: Equatable {
        case empty
        case mismatch

        var message: String {
            switch self {
            case .empty: L10n.tr("Enter a password.")
            case .mismatch: L10n.tr("The passwords don't match.")
            }
        }
    }

    static func validate(password: String, confirmation: String) -> ValidationError? {
        if password.isEmpty { return .empty }
        if password != confirmation { return .mismatch }
        return nil
    }
}
