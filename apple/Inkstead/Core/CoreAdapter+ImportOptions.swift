// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the core's import options, PDF exports, backups and OneNote
// through a Microsoft account (ORG-19) to ImportOptionsTypes.swift.
// Compiled only when the core is linked.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

private extension InksteadCore.ImportOptions {
    init(_ c: ImportChoices) {
        self.init(keepFolders: c.keepFolders, keepInk: c.keepInk, recordings: c.recordings)
    }
}

extension NotebookImportReport {
    init(_ r: InksteadCore.NotebookImport) {
        self.init(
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

extension CoreLibraryBackend: ImportOptionsBackend {
    func importNotebook(at sourcePath: String, into parent: String, choices: ImportChoices) throws -> NotebookImportReport {
        try NotebookImportReport(library.importNotebookWith(
            sourcePath: sourcePath, parent: parent, options: InksteadCore.ImportOptions(choices)
        ))
    }

    func importPDFExport(at sourcePath: String, into parent: String, choices: ImportChoices) throws -> NotebookImportReport {
        try NotebookImportReport(library.importPdfExport(
            sourcePath: sourcePath, parent: parent, options: InksteadCore.ImportOptions(choices)
        ))
    }

    func importAppExport(at path: String, into parent: String, choices: ImportChoices) throws -> ImportReport {
        try ImportReport(library.importAppExportWith(
            path: path, parent: parent, options: InksteadCore.ImportOptions(choices)
        ))
    }

    func importBackup(at path: String, into parent: String, choices: ImportChoices) throws -> ImportReport {
        try ImportReport(library.importBackup(
            path: path, parent: parent, options: InksteadCore.ImportOptions(choices)
        ))
    }
}

/// OneNote through the core (Microsoft Graph).
struct CoreOneNoteService: OneNoteService {
    func signInStart(clientID: String, redirectURI: String) throws -> CloudSignInRequest {
        let r = try InksteadCore.onenoteSignInStart(clientId: clientID, redirectUri: redirectURI)
        guard let url = URL(string: r.url) else { throw CloudSignInError.badURL }
        return CloudSignInRequest(url: url, state: r.state)
    }

    func signInFinish(redirect: URL) throws -> OneNoteSession {
        CoreOneNoteSession(try InksteadCore.onenoteSignInFinish(redirectUrl: redirect.absoluteString))
    }
}

final class CoreOneNoteSession: OneNoteSession {
    private let account: InksteadCore.OneNoteAccount

    init(_ account: InksteadCore.OneNoteAccount) {
        self.account = account
    }

    func notebooks() throws -> [OneNoteNotebookInfo] {
        try account.notebooks().map { n in
            OneNoteNotebookInfo(
                id: n.id, name: n.name,
                sections: n.sections.map { OneNoteSectionInfo(id: $0.id, name: $0.name, groups: $0.groups) }
            )
        }
    }

    func importNotebooks(_ ids: [String], into parent: String, library: LibraryBackend, choices: ImportChoices) throws -> ImportReport {
        guard let core = library as? CoreLibraryBackend else { throw OneNoteError.unavailable }
        return try ImportReport(account.importInto(
            library: core.library, ids: ids, parent: parent, options: InksteadCore.ImportOptions(choices)
        ))
    }

    func progress() -> OneNoteProgressInfo {
        let p = account.progress()
        return OneNoteProgressInfo(
            sectionsDone: Int(p.sectionsDone), sections: Int(p.sections),
            pagesDone: Int(p.pagesDone), pages: Int(p.pages), title: p.title
        )
    }

    func cancel() { account.cancel() }
    func signOut() { account.signOut() }
}
#endif
