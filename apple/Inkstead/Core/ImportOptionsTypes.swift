// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Finishing ORG-19 on the iPad: the import sheet's options (flow 1, "3.
// Options"), PDF exports with their ink recovered, whole backups, and
// OneNote through a Microsoft account. The core does the work; only
// CoreAdapter+ImportOptions.swift talks to it.

/// The choices of the import sheet. The first three go to the core; the
/// last is the app's: the new notebooks go to the front of the handwriting
/// queue.
struct ImportChoices: Equatable {
    var keepFolders = true
    var keepInk = true
    var recordings = true
    var recognizeNow = false
}

/// What each option does, in the order of the sheet.
enum ImportOption: String, CaseIterable, Identifiable {
    case folders, ink, recordings, recognize

    var id: String { rawValue }

    var label: String {
        switch self {
        case .folders: L10n.tr("Keep the folder structure")
        case .ink: L10n.tr("Keep handwriting as ink")
        case .recordings: L10n.tr("Bring recordings along")
        case .recognize: L10n.tr("Recognize handwriting now")
        }
    }

    var meta: String {
        switch self {
        case .folders: L10n.tr("Folders and subjects become folders in your library.")
        case .ink: L10n.tr("Strokes stay editable. Turn off to bring pages over as flat images.")
        case .recordings: L10n.tr("Audio stays linked to the moment it was written.")
        case .recognize: L10n.tr("Makes everything searchable right away. Takes longer and uses more battery.")
        }
    }

    func isOn(_ c: ImportChoices) -> Bool {
        switch self {
        case .folders: c.keepFolders
        case .ink: c.keepInk
        case .recordings: c.recordings
        case .recognize: c.recognizeNow
        }
    }

    func toggled(_ c: ImportChoices) -> ImportChoices {
        var c = c
        switch self {
        case .folders: c.keepFolders.toggle()
        case .ink: c.keepInk.toggle()
        case .recordings: c.recordings.toggle()
        case .recognize: c.recognizeNow.toggle()
        }
        return c
    }
}

/// The core's imports with the options. The core backend conforms; the
/// stub copies files as before.
protocol ImportOptionsBackend: AnyObject {
    func importNotebook(at sourcePath: String, into parent: String, choices: ImportChoices) throws -> NotebookImportReport
    /// A Noteful or StarNote PDF export: its handwriting comes back as ink.
    func importPDFExport(at sourcePath: String, into parent: String, choices: ImportChoices) throws -> NotebookImportReport
    func importAppExport(at path: String, into parent: String, choices: ImportChoices) throws -> ImportReport
    /// A whole backup, a folder or an archive (`.zip`, Noteful's `.nbk`).
    func importBackup(at path: String, into parent: String, choices: ImportChoices) throws -> ImportReport
}

extension LibraryBackend {
    var importOptionsBackend: ImportOptionsBackend? { self as? ImportOptionsBackend }
}

enum BackupFileTypes {
    static let extensions: Set<String> = ["zip", "nbk"]

    static func isBackup(_ url: URL) -> Bool {
        extensions.contains(url.pathExtension.lowercased())
    }
}

// MARK: - OneNote through a Microsoft account

struct OneNoteSectionInfo: Equatable, Identifiable, Hashable {
    let id: String
    let name: String
    /// Section groups it is in, outermost first.
    let groups: [String]
}

struct OneNoteNotebookInfo: Equatable, Identifiable, Hashable {
    let id: String
    let name: String
    let sections: [OneNoteSectionInfo]

    /// "3 sections".
    var sectionsText: String { L10n.tr("\(sections.count) sections") }
}

struct OneNoteProgressInfo: Equatable {
    var sectionsDone = 0
    var sections = 0
    var pagesDone = 0
    var pages = 0
    var title = ""
}

/// A signed-in Microsoft account, for one import. Its calls wait for the
/// network and run off the main thread.
protocol OneNoteSession: AnyObject {
    func notebooks() throws -> [OneNoteNotebookInfo]
    func importNotebooks(_ ids: [String], into parent: String, library: LibraryBackend, choices: ImportChoices) throws -> ImportReport
    func progress() -> OneNoteProgressInfo
    func cancel()
    func signOut()
}

/// Starts and finishes the sign-in.
protocol OneNoteService {
    func signInStart(clientID: String, redirectURI: String) throws -> CloudSignInRequest
    func signInFinish(redirect: URL) throws -> OneNoteSession
}

enum OneNoteError: LocalizedError {
    case unavailable

    var errorDescription: String? {
        L10n.tr("Signing in to Microsoft needs the Inkstead core.")
    }
}

/// The Microsoft Entra app of this build, never from the source.
///
/// Info.plist keys (from build settings of the same name, see project.yml):
/// - `InksteadOneNoteClientID` (`INKSTEAD_ONENOTE_CLIENT_ID`): the application (client) id
///   of a Microsoft Entra app registration, a public client for personal and work or school
///   accounts with the delegated permission `Notes.Read`. When it is empty the OneDrive id is
///   used, so one app registration can serve both.
/// - `InksteadOneNoteRedirectURI` (`INKSTEAD_ONENOTE_REDIRECT_URI`): optional; the default is
///   Microsoft's form for iOS apps, "msauth.<bundle id>://auth".
enum OneNoteConfig {
    static let clientIDKey = "InksteadOneNoteClientID"
    static let redirectKey = "InksteadOneNoteRedirectURI"

    static func clientID(info: [String: Any]? = Bundle.main.infoDictionary) -> String {
        let own = value(clientIDKey, in: info)
        return own.isEmpty ? CloudConfig.clientID(for: .oneDrive, info: info) : own
    }

    static func redirectURI(info: [String: Any]? = Bundle.main.infoDictionary) -> String {
        let configured = value(redirectKey, in: info)
        if !configured.isEmpty { return configured }
        let bundle = (info?["CFBundleIdentifier"] as? String) ?? ""
        return clientID(info: info).isEmpty || bundle.isEmpty ? "" : "msauth.\(bundle)://auth"
    }

    /// False when the build has no client id: the button is shown dimmed.
    static func isConfigured(info: [String: Any]? = Bundle.main.infoDictionary) -> Bool {
        if ProcessInfo.processInfo.arguments.contains("-onenote.stub") { return true }
        return !clientID(info: info).isEmpty && URL(string: redirectURI(info: info))?.scheme != nil
    }

    private static func value(_ key: String, in info: [String: Any]?) -> String {
        let raw = (info?[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return raw.hasPrefix("$(") || raw.hasPrefix("${") ? "" : raw
    }

    /// The service of this build: the core's, or a stand-in for UI tests
    /// (`-onenote.stub`) and builds without the core.
    static var service: OneNoteService {
        if ProcessInfo.processInfo.arguments.contains("-onenote.stub") { return StubOneNoteService() }
        #if canImport(InksteadCore)
        return CoreOneNoteService()
        #else
        return StubOneNoteService(available: false)
        #endif
    }
}

/// A made-up account with two notebooks, for UI tests and the stub build:
/// it imports one note per section.
struct StubOneNoteService: OneNoteService {
    var available = true

    func signInStart(clientID: String, redirectURI: String) throws -> CloudSignInRequest {
        guard available else { throw OneNoteError.unavailable }
        guard let url = URL(string: "https://login.example/onenote?state=stub") else { throw OneNoteError.unavailable }
        return CloudSignInRequest(url: url, state: "stub")
    }

    func signInFinish(redirect: URL) throws -> OneNoteSession {
        guard available else { throw OneNoteError.unavailable }
        return StubOneNoteSession()
    }
}

final class StubOneNoteSession: OneNoteSession {
    private let lock = NSLock()
    private var state = OneNoteProgressInfo()
    private var stopped = false
    private(set) var signedOut = false

    static let books = [
        OneNoteNotebookInfo(id: "nb-school", name: "School", sections: [
            OneNoteSectionInfo(id: "s-bio", name: "Biology", groups: []),
            OneNoteSectionInfo(id: "s-chem", name: "Chemistry", groups: ["Year 2"]),
        ]),
        OneNoteNotebookInfo(id: "nb-home", name: "Home", sections: [
            OneNoteSectionInfo(id: "s-recipes", name: "Recipes", groups: []),
        ]),
    ]

    func notebooks() throws -> [OneNoteNotebookInfo] {
        guard !signedOut else { throw CloudSignInError.cancelled }
        return Self.books
    }

    func importNotebooks(_ ids: [String], into parent: String, library: LibraryBackend, choices: ImportChoices) throws -> ImportReport {
        let books = Self.books.filter { ids.contains($0.id) }
        let sections = books.flatMap(\.sections)
        lock.withLock { state = OneNoteProgressInfo(sections: sections.count, pages: sections.count) }
        let name = books.count == 1 ? books[0].name : "OneNote"
        let top = try library.createFolder(in: parent, name: name)
        var notes = 0
        for section in sections {
            if lock.withLock({ stopped }) { throw CloudSignInError.cancelled }
            let folder = choices.keepFolders ? try library.createFolder(in: top.path, name: section.name).path : top.path
            _ = try library.createNote(in: folder, title: section.name)
            notes += 1
            lock.withLock {
                state.pagesDone += 1
                state.sectionsDone += 1
                state.title = section.name
            }
        }
        return ImportReport(
            source: .onenote, folder: top.path, notes: notes, notebooks: 0, files: 0,
            folders: choices.keepFolders ? sections.count : 0, relinked: 0, issues: [], issueCount: 0,
            unresolvedLinks: 0, plugins: []
        )
    }

    func progress() -> OneNoteProgressInfo { lock.withLock { state } }
    func cancel() { lock.withLock { stopped = true } }
    func signOut() { signedOut = true }
}
