// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import SwiftUI
import UniformTypeIdentifiers

// Flow 1, the import sheet: the apps it knows (Choose app A1), what each
// accepts and how to export from it (Choose backup A1), the import running
// with what came in so far (Importing A2), and the summary (Report A2). The
// work itself is done by the importers the app already has: the core's
// notebook importer, its app-export and folder imports, and file import.

/// A group of apps on the first step of the sheet.
enum ImportAppGroup: CaseIterable, Identifiable {
    case handwriting, text, other

    var id: Self { self }

    var title: String {
        switch self {
        case .handwriting: L10n.tr("Handwriting apps")
        case .text: L10n.tr("Text and Markdown")
        case .other: L10n.tr("Anything else")
        }
    }
}

/// An app notes can come from, in the order of the sheet.
enum ImportApp: String, CaseIterable, Identifiable {
    case goodnotes, notability, onenote, noteful, starnote
    case obsidian, niman, evernote
    case other

    var id: String { rawValue }

    /// How the picked files are brought in.
    enum Importer {
        /// Goodnotes and Notability notebooks, converted by the core.
        case notebooks
        /// PDFs, copied as they are.
        case pdfs
        /// An Evernote `.enex` or a OneNote `.one`, `.onepkg` or `.mht`,
        /// each as a new folder of notes.
        case appExport
        /// A folder of Markdown notes, as a new folder.
        case folder
        /// Anything Import takes; a picked folder comes in as a folder.
        case files
    }

    var group: ImportAppGroup {
        switch self {
        case .goodnotes, .notability, .onenote, .noteful, .starnote: .handwriting
        case .obsidian, .niman, .evernote: .text
        case .other: .other
        }
    }

    /// The app's own name; "Other files" is ours.
    var name: String {
        switch self {
        case .goodnotes: "Goodnotes"
        case .notability: "Notability"
        case .onenote: "OneNote"
        case .noteful: "Noteful"
        case .starnote: "StarNote"
        case .obsidian: "Obsidian"
        case .niman: "Niman"
        case .evernote: "Evernote"
        case .other: L10n.tr("Other files")
        }
    }

    var initial: String { self == .other ? "+" : String(name.prefix(1)) }

    var what: String {
        switch self {
        case .goodnotes: L10n.tr("Notebooks with editable ink")
        case .notability: L10n.tr("Notes with ink and audio")
        case .onenote: L10n.tr("Notebooks, pages and ink")
        case .noteful, .starnote: L10n.tr("Notebooks exported as PDF")
        case .obsidian: L10n.tr("A vault of Markdown notes")
        case .niman: L10n.tr("A folder of Markdown notes")
        case .evernote: L10n.tr("Notes from an .enex export")
        case .other: L10n.tr("PDF, ePub, images, Markdown, Apple Notes, Keep, Bear or Notion exports")
        }
    }

    /// What "Choose in Files" takes.
    var accepts: String {
        switch self {
        case .goodnotes: L10n.tr("A .goodnotes file or a full backup folder")
        case .notability: L10n.tr(".note files or an auto-backup folder")
        case .onenote: L10n.tr("A section (.one), a notebook (.onepkg) or a web page (.mht)")
        case .noteful, .starnote: L10n.tr("PDF files, a folder of PDFs or a backup (.zip, .nbk)")
        case .obsidian: L10n.tr("Your vault folder")
        case .niman: L10n.tr("The Niman notes folder")
        case .evernote: L10n.tr("One or more .enex files")
        case .other: L10n.tr("Files or folders")
        }
    }

    /// How to get the notes out of the app.
    var steps: [String] {
        switch self {
        case .goodnotes:
            [L10n.tr("In Goodnotes, open Settings, then Backup."),
             L10n.tr("Choose a backup folder and wait until it is up to date.")]
        case .notability:
            [L10n.tr("In Notability, open Settings, then Auto-backup."),
             L10n.tr("Pick a cloud service and the .note format.")]
        case .onenote:
            [L10n.tr("In OneNote on a computer, choose File, then Export, and export a section or a notebook."),
             L10n.tr("Put the file in Files. Nothing is changed in OneNote.")]
        case .obsidian:
            [L10n.tr("Find your vault folder in Files."),
             L10n.tr("Links, tags and attachments stay as they are.")]
        case .evernote:
            [L10n.tr("In Evernote on a computer, right-click a notebook and choose Export."),
             L10n.tr("Save as .enex and put the file in Files.")]
        case .noteful:
            [L10n.tr("In Noteful, select notebooks and choose Export as PDF."),
             L10n.tr("Save them to a folder in Files.")]
        case .starnote:
            [L10n.tr("In StarNote, open a notebook and choose Share, then PDF."),
             L10n.tr("Save the files to a folder in Files.")]
        case .niman:
            [L10n.tr("Niman already keeps notes as Markdown files."),
             L10n.tr("Choose that folder; nothing is copied until you start.")]
        case .other:
            [L10n.tr("Export from the other app as PDF, Markdown or HTML."),
             L10n.tr("Choose the files or the folder here.")]
        }
    }

    var importer: Importer {
        switch self {
        case .goodnotes, .notability: .notebooks
        case .noteful, .starnote: .pdfs
        case .onenote, .evernote: .appExport
        case .obsidian, .niman: .folder
        case .other: .files
        }
    }

    /// The picker's types.
    var contentTypes: [UTType] {
        switch self {
        case .goodnotes: Self.types(["goodnotes"]) + [.folder]
        case .notability: Self.types(["note"]) + [.folder]
        case .onenote: ExchangeController.contentTypes(.onenote)
        case .noteful, .starnote: [.pdf, .folder, .zip] + Self.types(["nbk"])
        case .obsidian, .niman: [.folder]
        case .evernote: ExchangeController.contentTypes(.evernote)
        case .other: ImportTypes.all + [.folder]
        }
    }

    var allowsMultiple: Bool { importer != .folder }

    /// OneNote can be read straight from a Microsoft account.
    var signsIn: Bool { self == .onenote }

    /// The steps when signing in instead of exporting.
    var signInSteps: [String] {
        [L10n.tr("Sign in with the Microsoft account that holds your notebooks."),
         L10n.tr("Pick the notebooks to bring over. Nothing is changed in OneNote.")]
    }

    /// The options of "3. Options" that do something for this app.
    var options: [ImportOption] {
        switch self {
        case .goodnotes, .noteful, .starnote: [.folders, .ink, .recognize]
        case .notability: [.folders, .ink, .recordings, .recognize]
        case .onenote: [.folders, .ink, .recordings, .recognize]
        case .evernote: []
        case .obsidian, .niman, .other: []
        }
    }

    /// The file extensions taken from a picked folder, for the apps whose
    /// backup is a folder of files.
    var folderExtensions: Set<String>? {
        switch self {
        case .goodnotes: ["goodnotes"]
        case .notability: ["note"]
        case .noteful, .starnote: ["pdf", "zip", "nbk"]
        default: nil
        }
    }

    /// Notebooks and PDFs come into a new folder named after the app; the
    /// app exports and folders make their own; other files go where Import
    /// was opened.
    var makesFolder: Bool { importer == .notebooks || importer == .pdfs }

    private static func types(_ extensions: [String]) -> [UTType] {
        extensions.compactMap { UTType(filenameExtension: $0, conformingTo: .data) }
    }

    /// The groups with the apps whose name, description or accepted files
    /// match `query`; empty groups are left out.
    static func groups(matching query: String) -> [(group: ImportAppGroup, apps: [ImportApp])] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let apps = allCases.filter { app in
            needle.isEmpty || [app.name, app.what, app.accepts].contains {
                $0.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
        }
        return ImportAppGroup.allCases.compactMap { group in
            let inGroup = apps.filter { $0.group == group }
            return inGroup.isEmpty ? nil : (group, inGroup)
        }
    }
}

/// The PDF shortcut uses the plain-file importer and the current destination.
enum ImportFileChoice {
    case export, pdfOnly

    var directImporter: ImportApp? { self == .pdfOnly ? .other : nil }

    func contentTypes(for app: ImportApp?) -> [UTType] {
        self == .pdfOnly ? [.pdf] : (app?.contentTypes ?? [])
    }

    func allowsMultiple(for app: ImportApp?) -> Bool {
        self == .pdfOnly || app?.allowsMultiple == true
    }
}

/// What a finished import brought in, as the report shows it.
struct ImportSummary: Identifiable {
    enum Noun: Equatable {
        case notebooks, notes, files, items
    }

    struct Tile: Identifiable {
        let id = UUID()
        let value: Int
        let label: String
    }

    /// What the button beside a finding does.
    enum Action: Equatable {
        /// Opens the item the finding is about ("Open pages").
        case open(String)
        /// Says how to remove the password in the other app.
        case howToUnlock(String)
    }

    struct Issue: Identifiable {
        let id: String
        let icon: String
        let title: Text
        let detail: Text
        /// The issue as lines for the saved report.
        let lines: [String]
        var action: Action?

        var actionTitle: String? {
            switch action {
            case .open: L10n.tr("Open pages")
            case .howToUnlock: L10n.tr("How to unlock")
            case nil: nil
            }
        }
    }

    /// How to remove a password in the app the notes came from.
    static func unlockSteps(appName: String) -> String {
        switch appName {
        case "OneNote":
            L10n.tr("In OneNote, open the section, choose Review, then Password, and remove the password. Then import it again.")
        case "Evernote":
            L10n.tr("In Evernote, open the note, decrypt the text with its passphrase and choose Decrypt permanently. Then export it again.")
        default:
            L10n.tr("Open the notes in \(appName), remove their password there and export them again.")
        }
    }

    let id = UUID()
    /// The app's name; nil when the files came from no app in particular.
    var appName: String?
    /// Item path of the folder the import went into ("" is All notes).
    var folder: String
    var noun: Noun
    var count: Int
    var tiles: [Tile]
    var issues: [Issue]

    var folderName: String { folder.isEmpty ? L10n.tr("All notes") : LibraryPath.lastComponent(folder) }

    /// "212 notebooks are here".
    var headline: String {
        switch noun {
        case .notebooks: L10n.tr("\(count) notebooks are here")
        case .notes: L10n.tr("\(count) notes are here")
        case .files: L10n.tr("\(count) files are here")
        case .items: L10n.tr("\(count) items are here")
        }
    }

    /// "Imported from Goodnotes into the folder “Imported from Goodnotes”."
    var subtitle: String {
        if let appName {
            return L10n.tr("Imported from \(appName) into the folder “\(folderName)”.")
        }
        return L10n.tr("Imported into the folder “\(folderName)”.")
    }

    /// "2 things need a look".
    var issuesTitle: String { L10n.tr("\(issues.count) things need a look") }

    /// The toast after an import that ran in the background.
    var toastMessage: String {
        let done: String
        switch noun {
        case .notebooks: done = L10n.tr("\(count) notebooks imported.")
        case .notes: done = L10n.tr("\(count) notes imported.")
        case .files: done = L10n.tr("\(count) files imported.")
        case .items: done = L10n.tr("\(count) items imported.")
        }
        guard !issues.isEmpty else { return done }
        return done + " " + L10n.tr("\(issues.count) items need a look.")
    }

    /// The report as text, for "Save full report".
    var reportText: String {
        var lines = [headline, subtitle, ""]
        lines += tiles.map { "\($0.label): \($0.value)" }
        for issue in issues {
            lines.append("")
            lines += issue.lines
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Making one

    /// From Goodnotes or Notability notebooks, PDFs and other files.
    static func make(
        app: ImportApp, folder: String, notebooks: [NotebookImportReport], files: [LibraryEntry],
        exchange: [ImportReport], failed: [String],
        skippedDuplicates: [String] = [],
        skippedPassword: [String] = []
    ) -> ImportSummary {
        var tiles: [Tile] = []
        var issues: [Issue] = []
        let notebookCount = notebooks.count
        let pages = notebooks.reduce(0) { $0 + $1.pages }
        let notes = exchange.reduce(0) { $0 + $1.notes }
        let exchangeNotebooks = exchange.reduce(0) { $0 + $1.notebooks }
        let exchangeFiles = exchange.reduce(0) { $0 + $1.files }
        let fileCount = files.count

        let noun: Noun
        let count: Int
        if notebookCount > 0, fileCount == 0, exchange.isEmpty {
            noun = .notebooks
            count = notebookCount
        } else if !exchange.isEmpty, notebookCount == 0, fileCount == 0 {
            noun = notes > 0 || exchangeNotebooks == 0 ? .notes : .notebooks
            count = notes > 0 || exchangeNotebooks == 0 ? notes : exchangeNotebooks
        } else if fileCount > 0, notebookCount == 0, exchange.isEmpty {
            noun = .files
            count = fileCount
        } else {
            noun = .items
            count = notebookCount + fileCount + notes + exchangeNotebooks
        }

        if notebookCount > 0 {
            let label = failed.isEmpty || fileCount > 0
                ? L10n.tr("notebooks")
                : L10n.tr("notebooks, \(failed.count) skipped")
            tiles.append(Tile(value: notebookCount, label: label))
            tiles.append(Tile(value: pages, label: L10n.tr("pages, ink kept as strokes")))
        }
        if fileCount > 0 {
            let label = failed.isEmpty || notebookCount > 0
                ? L10n.tr("files")
                : L10n.tr("files, \(failed.count) skipped")
            tiles.append(Tile(value: fileCount, label: label))
        }
        if !exchange.isEmpty {
            tiles.append(Tile(value: notes, label: L10n.tr("Notes")))
            if exchangeNotebooks > 0 { tiles.append(Tile(value: exchangeNotebooks, label: L10n.tr("Notebooks"))) }
            tiles.append(Tile(value: exchangeFiles, label: L10n.tr("Pictures and files")))
            let relinked = exchange.reduce(0) { $0 + $1.relinked }
            if relinked > 0 { tiles.append(Tile(value: relinked, label: L10n.tr("Links updated"))) }
        }

        for report in notebooks where !report.issues.isEmpty {
            let lines = report.summary.components(separatedBy: "\n").dropFirst()
            issues.append(Issue(
                id: "notebook.\(report.title).\(issues.count)", icon: "photo",
                title: Text(verbatim: report.title),
                detail: Text(verbatim: lines.joined(separator: " ")),
                lines: [report.title] + lines.map { "  " + $0 },
                action: report.items.first.map { .open($0.path) }
            ))
        }
        for report in exchange {
            for finding in ImportFinding.list(report) {
                let source = app == .other ? (report.source == .onenote ? "OneNote" : report.source == .evernote ? "Evernote" : "") : app.name
                let action: Action? = switch finding.id {
                case "encrypted", "encryptedText": source.isEmpty ? nil : .howToUnlock(source)
                default: nil
                }
                issues.append(Issue(
                    id: "\(report.folder).\(finding.id)", icon: finding.icon,
                    title: Text(finding.title), detail: Text(finding.detail),
                    lines: [L10n.tr(finding.titleText)] + finding.entries.map { "  " + $0 },
                    action: action
                ))
            }
        }
        if !skippedDuplicates.isEmpty {
            let n = skippedDuplicates.count
            issues.append(Issue(
                id: "duplicates", icon: "doc.on.doc",
                title: Text(verbatim: L10n.tr("Already in your library: \(n)")),
                detail: Text(verbatim: skippedDuplicates.joined(separator: ", ")),
                lines: [L10n.tr("Already in your library: \(n)")] + skippedDuplicates.map { "  " + $0 }
            ))
        }
        if !skippedPassword.isEmpty {
            let n = skippedPassword.count
            issues.append(Issue(
                id: "passwordSkipped", icon: "lock",
                title: Text(verbatim: L10n.tr("Skipped password-protected archives: \(n)")),
                detail: Text(verbatim: skippedPassword.joined(separator: ", ")),
                lines: [L10n.tr("Skipped password-protected archives: \(n)")] + skippedPassword.map { "  " + $0 }
            ))
        }
        if !failed.isEmpty {
            let n = failed.count
            issues.append(Issue(
                id: "failed", icon: "exclamationmark.triangle",
                title: Text(verbatim: L10n.tr("Could not be read: \(n)")),
                detail: Text(verbatim: failed.joined(separator: ", ")),
                lines: [L10n.tr("Could not be read: \(n)")] + failed.map { "  " + $0 }
            ))
        }
        let into = exchange.first?.folder ?? folder
        return ImportSummary(
            appName: app == .other ? nil : app.name, folder: into, noun: noun, count: count,
            tiles: tiles, issues: issues
        )
    }

    /// From an import the toolbar's menu started (a vault or a .zip).
    static func make(_ report: ImportReport) -> ImportSummary {
        var summary = make(app: .other, folder: report.folder, notebooks: [], files: [], exchange: [report], failed: [])
        switch report.source {
        case .obsidian: summary.appName = "Obsidian"
        case .evernote: summary.appName = "Evernote"
        case .onenote: summary.appName = "OneNote"
        case .inkstead: summary.appName = "Inkstead"
        case .folder: summary.appName = nil
        }
        return summary
    }
}

/// What to do when an imported item matches one already in the target folder (flow 1).
enum ImportDuplicateChoice: Equatable {
    case skip
    case importAnyway
}

/// Applies a user's duplicate decision to the current item and optionally to the rest of the batch.
struct ImportDuplicateBatchState {
    private(set) var rememberedChoice: ImportDuplicateChoice?

    mutating func decision(
        prompt: () async -> (ImportDuplicateChoice, Bool)
    ) async -> ImportDuplicateChoice {
        if let rememberedChoice { return rememberedChoice }
        let (choice, applyToRemaining) = await prompt()
        if applyToRemaining { rememberedChoice = choice }
        return choice
    }
}

/// Keep report snapshots only for the lifetime of the open library. Paths in
/// old reports may have been reused, so snapshots have no live file actions.
@MainActor
final class ImportHistory {
    struct Report: Identifiable {
        let id = UUID()
        let date = Date()
        let title: String
        let text: String
    }

    private static let sessions = NSMapTable<AnyObject, ImportHistory>(
        keyOptions: [.weakMemory, .objectPointerPersonality], valueOptions: .strongMemory
    )
    private(set) var reports: [Report] = []

    static func session(for library: AnyObject) -> ImportHistory {
        if let existing = sessions.object(forKey: library) { return existing }
        let history = ImportHistory()
        sessions.setObject(history, forKey: library)
        return history
    }

    func record(_ summary: ImportSummary) {
        let title = [summary.appName ?? summary.folderName, summary.headline].joined(separator: " · ")
        reports.insert(Report(title: title, text: summary.reportText), at: 0)
        reports = Array(reports.prefix(20))
    }
}

/// One import from the sheet, running off the main thread. It lives in the
/// store, so it keeps going when the sheet closes ("Continue in
/// background"); the toast says when it is done.
@MainActor
@Observable
final class ImportRun {
    let app: ImportApp
    /// Where Import was opened.
    let parent: String
    private(set) var total = 0
    private(set) var done = 0
    /// What came in so far, for the shelf.
    private(set) var arrived: [LibraryEntry] = []
    private(set) var pages = 0
    private(set) var summary: ImportSummary?
    /// Bumped when the run is done.
    var isFinished: Bool { summary != nil }

    /// The sheet's options for this run.
    let choices: ImportChoices
    /// Signed in to a Microsoft account: the run reads OneNote from there.
    private(set) var readsAccount = false
    /// Several files or notebooks: the run can stop after the one it is on.
    private(set) var canStop = false
    /// Stop was asked: what came over so far stays, the rest is left out.
    private(set) var isStopping = false

    /// Stops after the item being read now; the report shows what came over.
    func stop() {
        guard canStop else { return }
        isStopping = true
    }

    init(app: ImportApp, parent: String, choices: ImportChoices = ImportChoices()) {
        self.app = app
        self.parent = parent
        self.choices = choices
    }

    var percent: Int { Self.percent(done: done, total: total, finished: isFinished) }

    var progressText: String {
        if readsAccount {
            if isFinished || (total > 0 && done >= total) { return L10n.tr("Finishing up") }
            return L10n.tr("Page \(min(done + 1, max(total, 1))) of \(max(total, 1))")
        }
        return Self.progressText(app: app, done: done, total: total, finished: isFinished)
    }

    /// The sidebar's line while an import runs (flow 1): "Importing, 62%".
    static func sidebarLabel(percent: Int) -> String {
        AO.tr("Importing, \(AO.percent(percent))")
    }

    nonisolated static func percent(done: Int, total: Int, finished: Bool) -> Int {
        if finished { return 100 }
        guard total > 0 else { return 0 }
        return min(99, done * 100 / total)
    }

    /// "Notebook 3 of 12", "File 2 of 5", or for one folder "Reading the folder".
    static func progressText(app: ImportApp, done: Int, total: Int, finished: Bool) -> String {
        if finished || (total > 0 && done >= total) { return L10n.tr("Finishing up") }
        let current = min(done + 1, max(total, 1))
        switch app.importer {
        case .notebooks: return L10n.tr("Notebook \(current) of \(max(total, 1))")
        case .folder: return L10n.tr("Reading the folder")
        case .appExport, .pdfs, .files: return L10n.tr("File \(current) of \(max(total, 1))")
        }
    }

    /// A password prompt waiting on the user for an encrypted `.zip.age` or password-protected `.zip` archive.
    struct PasswordRequest: Identifiable, Equatable {
        let id = UUID()
        let fileName: String
        var error: String?
    }

    /// A duplicate prompt waiting on the user when an imported item already exists in the folder.
    struct DuplicateRequest: Identifiable, Equatable {
        let id = UUID()
        let itemName: String
        let folderName: String
        let remainingDuplicates: Int
    }

    enum PasswordOutcome: Equatable {
        case password(String)
        case skipped
        case cancelled
    }

    var passwordRequest: PasswordRequest?
    private var passwordContinuation: CheckedContinuation<PasswordOutcome, Never>?

    var duplicateRequest: DuplicateRequest?
    private var duplicateContinuation: CheckedContinuation<(ImportDuplicateChoice, Bool), Never>?

    private(set) var skippedDuplicates: [String] = []
    private(set) var skippedPasswordArchives: [String] = []

    /// True while the import is paused mid-way waiting for a duplicate or password decision.
    var needsDecision: Bool { duplicateRequest != nil || passwordRequest != nil }

    /// The active import banner's status text.
    var bannerLabel: String {
        needsDecision ? L10n.tr("Waiting for your choice") : Self.sidebarLabel(percent: percent)
    }

    /// The active import banner's button label: "Decide" when paused for input, "Show progress" otherwise.
    var bannerActionTitle: String {
        needsDecision ? L10n.tr("Decide") : L10n.tr("Show progress")
    }

    func requestPassword(for fileName: String, error: String?) async -> PasswordOutcome {
        passwordRequest = PasswordRequest(fileName: fileName, error: error)
        return await withCheckedContinuation { continuation in
            passwordContinuation = continuation
        }
    }

    func submitPassword(_ password: String) {
        let continuation = passwordContinuation
        passwordContinuation = nil
        passwordRequest = nil
        continuation?.resume(returning: .password(password))
    }

    func skipPassword() {
        let continuation = passwordContinuation
        passwordContinuation = nil
        passwordRequest = nil
        continuation?.resume(returning: .skipped)
    }

    func cancelPassword() {
        let continuation = passwordContinuation
        passwordContinuation = nil
        passwordRequest = nil
        continuation?.resume(returning: .cancelled)
    }

    func requestDuplicateDecision(
        for itemName: String,
        folderName: String,
        remainingDuplicates: Int
    ) async -> (ImportDuplicateChoice, Bool) {
        duplicateRequest = DuplicateRequest(
            itemName: itemName,
            folderName: folderName,
            remainingDuplicates: max(0, remainingDuplicates)
        )
        return await withCheckedContinuation { continuation in
            duplicateContinuation = continuation
        }
    }

    func resolveDuplicate(_ choice: ImportDuplicateChoice, applyToRemaining: Bool) {
        let continuation = duplicateContinuation
        duplicateContinuation = nil
        duplicateRequest = nil
        continuation?.resume(returning: (choice, applyToRemaining))
    }

    nonisolated static func candidateNames(for url: URL) -> [String] {
        let full = url.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let stem = url.deletingPathExtension().lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return full == stem ? [full] : [full, stem]
    }

    nonisolated static func isDuplicate(_ url: URL, existingNames: Set<String>) -> Bool {
        candidateNames(for: url).contains { !$0.isEmpty && existingNames.contains($0) }
    }

    nonisolated static func existingNames(in folder: String, backend: LibraryBackend) -> Set<String> {
        let entries = (try? backend.listFolder(folder, sort: SortSpec())) ?? []
        var names: Set<String> = []
        for entry in entries where entry.kind != .folder {
            let display = entry.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let file = entry.fileName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !display.isEmpty { names.insert(display) }
            if !file.isEmpty { names.insert(file) }
        }
        return names
    }

    /// What one picked item becomes, and the folder inside a picked backup
    /// folder it was in ("" for the top).
    private enum Work {
        case notebook(URL, String), file(URL, String), pdfExport(URL, String), backup(URL, String)
        case encryptedArchive(URL, String)
        case appExport(URL), folder(URL)

        var name: String { url.lastPathComponent }

        var url: URL {
            switch self {
            case .notebook(let url, _), .file(let url, _), .pdfExport(let url, _), .backup(let url, _),
                 .encryptedArchive(let url, _), .appExport(let url), .folder(let url): url
            }
        }

        var subfolder: String {
            switch self {
            case .notebook(_, let sub), .file(_, let sub), .pdfExport(_, let sub), .backup(_, let sub),
                 .encryptedArchive(_, let sub): sub
            case .appExport, .folder: ""
            }
        }
    }

    /// The work for the picked URLs: a backup folder of an app that keeps
    /// one file per notebook gives each file inside.
    nonisolated private static func work(for urls: [URL], app: ImportApp) -> [Work] {
        func subfolder(of file: URL, in root: URL) -> String { Self.subfolder(of: file, in: root) }
        var out: [Work] = []
        for url in urls {
            let isFolder = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            if isFolder {
                if let extensions = app.folderExtensions {
                    let found = (FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil)?
                        .compactMap { $0 as? URL } ?? [])
                        .filter { extensions.contains($0.pathExtension.lowercased()) }
                        .sorted { $0.path < $1.path }
                    out += found.map { file in
                        let sub = subfolder(of: file, in: url)
                        if EncryptedArchiveHelper.isEncryptedArchive(file) || EncryptedArchiveHelper.isPasswordProtectedZip(file) {
                            return .encryptedArchive(file, sub)
                        }
                        if BackupFileTypes.isBackup(file) { return .backup(file, sub) }
                        return app.importer == .notebooks ? .notebook(file, sub) : .pdfExport(file, sub)
                    }
                } else {
                    out.append(.folder(url))
                }
                continue
            }
            switch app.importer {
            case .notebooks: out.append(.notebook(url, ""))
            case .pdfs:
                if EncryptedArchiveHelper.isEncryptedArchive(url) || EncryptedArchiveHelper.isPasswordProtectedZip(url) {
                    out.append(.encryptedArchive(url, ""))
                } else {
                    out.append(BackupFileTypes.isBackup(url) ? .backup(url, "") : .pdfExport(url, ""))
                }
            case .appExport: out.append(.appExport(url))
            case .folder: out.append(.folder(url))
            case .files:
                if EncryptedArchiveHelper.isEncryptedArchive(url) || EncryptedArchiveHelper.isPasswordProtectedZip(url) {
                    out.append(.encryptedArchive(url, ""))
                } else {
                    out.append(NotebookFileTypes.isNotebook(url) ? .notebook(url, "") : .file(url, ""))
                }
            }
        }
        return out
    }

    /// "Year 2/Biology" for `root/Year 2/Biology/Cells.goodnotes`.
    nonisolated static func subfolder(of file: URL, in root: URL) -> String {
        let base = root.standardizedFileURL.pathComponents
        let parts = file.deletingLastPathComponent().standardizedFileURL.pathComponents
        guard parts.count > base.count, Array(parts.prefix(base.count)) == base else { return "" }
        return parts.dropFirst(base.count).joined(separator: "/")
    }

    func start(_ urls: [URL], store: LibraryStore, onFinish: @escaping (ImportSummary) -> Void) {
        guard let backend = store.backend else { return }
        let app = app
        Task { @MainActor in
            let scoped = urls.map { $0.startAccessingSecurityScopedResource() }
            defer { for (url, on) in zip(urls, scoped) where on { url.stopAccessingSecurityScopedResource() } }
            let box = UncheckedSendable(backend)
            let work = await Task.detached(priority: .userInitiated) { Self.work(for: urls, app: app) }.value
            total = work.count
            canStop = work.count > 1
            var folder = parent
            var priorAppFolder: String?
            if app.makesFolder, !work.isEmpty {
                let name = L10n.tr("Imported from \(app.name)")
                let candidate = LibraryPath.join(parent, name)
                if (try? backend.item(candidate)) != nil {
                    priorAppFolder = candidate
                }
                if let made = try? backend.createFolder(in: parent, name: name) { folder = made.path }
            }
            var notebooks: [NotebookImportReport] = []
            var files: [LibraryEntry] = []
            var exchange: [ImportReport] = []
            var failed: [String] = []
            let choices = choices
            var made: [String: String] = [:]
            var existingByFolder: [String: Set<String>] = [:]
            func knownNames(for targetFolder: String, subfolder: String) -> Set<String> {
                if let cached = existingByFolder[targetFolder] { return cached }
                var names = Self.existingNames(in: targetFolder, backend: backend)
                if let priorAppFolder {
                    let priorTarget = subfolder.isEmpty ? priorAppFolder : LibraryPath.join(priorAppFolder, subfolder)
                    names.formUnion(Self.existingNames(in: priorTarget, backend: backend))
                }
                existingByFolder[targetFolder] = names
                return names
            }
            var duplicateBatch = ImportDuplicateBatchState()
            for (index, item) in work.enumerated() {
                if isStopping { break }
                var into = folder
                if choices.keepFolders, !item.subfolder.isEmpty {
                    into = Self.folder(item.subfolder, in: folder, made: &made, backend: backend)
                }
                let target = into
                let checksDuplicate: Bool
                switch item {
                case .notebook, .pdfExport, .file: checksDuplicate = true
                case .appExport, .folder, .backup, .encryptedArchive: checksDuplicate = false
                }
                if checksDuplicate {
                    let existing = knownNames(for: target, subfolder: item.subfolder)
                    if Self.isDuplicate(item.url, existingNames: existing) {
                        let remainingDuplicates = work[(index + 1)...].filter { next in
                            switch next {
                            case .notebook, .pdfExport, .file:
                                let nextTarget = (choices.keepFolders && !next.subfolder.isEmpty)
                                    ? LibraryPath.join(folder, next.subfolder)
                                    : folder
                                return Self.isDuplicate(next.url, existingNames: knownNames(for: nextTarget, subfolder: next.subfolder))
                            case .appExport, .folder, .backup, .encryptedArchive:
                                return false
                            }
                        }.count
                        let displayFolder = target.isEmpty ? L10n.tr("All notes") : LibraryPath.lastComponent(target)
                        let choice = await duplicateBatch.decision {
                            await requestDuplicateDecision(
                                for: item.url.deletingPathExtension().lastPathComponent,
                                folderName: displayFolder,
                                remainingDuplicates: remainingDuplicates
                            )
                        }
                        if choice == .skip {
                            skippedDuplicates.append(item.name)
                            done += 1
                            continue
                        }
                    }
                }
                switch item {
                case .notebook(let url, _), .pdfExport(let url, _):
                    let path = url.path(percentEncoded: false)
                    let isPDF: Bool
                    if case .pdfExport = item { isPDF = true } else { isPDF = false }
                    let result: Result<NotebookImportReport, Error> = await Task.detached(priority: .userInitiated) {
                        if let options = box.value.importOptionsBackend {
                            return Result {
                                isPDF ? try options.importPDFExport(at: path, into: target, choices: choices)
                                    : try options.importNotebook(at: path, into: target, choices: choices)
                            }
                        }
                        guard !isPDF, let importer = box.value.notebookImporter else { return .failure(CocoaError(.featureUnsupported)) }
                        return Result { try importer.importNotebook(at: path, into: target) }
                    }.value
                    switch result {
                    case .success(let report):
                        notebooks.append(report)
                        arrived += report.items
                        pages += report.pages
                    case .failure:
                        // The stub has no notebook importer: the file is copied.
                        if box.value.importOptionsBackend == nil, let entry = try? backend.importFile(at: path, into: target) {
                            files.append(entry)
                            arrived.append(entry)
                        } else {
                            failed.append(item.name)
                        }
                    }
                case .file(let url, _):
                    if DocumentFileTypes.isOffice(url) || DocumentFileTypes.isOpenDocument(url) {
                        // DOC-11: a PDF made from it, and the original next to it.
                        if let pdf = try? await DocumentImporter.convertOffice(url, into: target, paper: .forLocale, backend: backend) {
                            files.append(pdf)
                            arrived.append(pdf)
                        }
                    }
                    let path = url.path(percentEncoded: false)
                    let result: Result<LibraryEntry, Error> = await Task.detached(priority: .userInitiated) {
                        Result { try box.value.importFile(at: path, into: target) }
                    }.value
                    if case .success(let entry) = result {
                        files.append(entry)
                        arrived.append(entry)
                    } else {
                        failed.append(item.name)
                    }
                case .appExport(let url), .folder(let url), .backup(let url, _):
                    let isFolder: Bool
                    if case .folder = item { isFolder = true } else { isFolder = false }
                    let isBackup: Bool
                    if case .backup = item { isBackup = true } else { isBackup = false }
                    let path = url.path(percentEncoded: false)
                    let result: Result<ImportReport, Error> = await Task.detached(priority: .userInitiated) {
                        if isBackup || !isFolder, let options = box.value.importOptionsBackend {
                            return Result {
                                isBackup ? try options.importBackup(at: path, into: target, choices: choices)
                                    : try options.importAppExport(at: path, into: target, choices: choices)
                            }
                        }
                        guard !isBackup, let exchanger = box.value as? ExchangeBackend else { return .failure(CocoaError(.featureUnsupported)) }
                        return Result {
                            isFolder ? try exchanger.importFolder(at: path, into: target)
                                : try exchanger.importAppExport(at: path, into: target)
                        }
                    }.value
                    switch result {
                    case .success(let report):
                        exchange.append(report)
                        if let entry = try? backend.item(report.folder) { arrived.append(entry) }
                    case .failure:
                        failed.append(item.name)
                    }
                case .encryptedArchive(let url, _):
                    let path = url.path(percentEncoded: false)
                    var lastError: String?
                    while true {
                        let outcome = await requestPassword(for: url.lastPathComponent, error: lastError)
                        let password: String
                        switch outcome {
                        case .password(let value):
                            password = value
                        case .skipped:
                            skippedPasswordArchives.append(item.name)
                            password = ""
                        case .cancelled:
                            failed.append(item.name)
                            password = ""
                        }
                        if outcome != .password(password) { break }
                        if password.isEmpty {
                            lastError = EncryptedArchiveHelper.ValidationError.empty.message
                            continue
                        }
                        let result: Result<ImportReport, Error> = await Task.detached(priority: .userInitiated) {
                            guard let exchanger = box.value as? ExchangeBackend else {
                                return .failure(CocoaError(.featureUnsupported))
                            }
                            return Result { try exchanger.importEncryptedArchive(at: path, into: target, password: password) }
                        }.value
                        switch result {
                        case .success(let report):
                            exchange.append(report)
                            if let entry = try? backend.item(report.folder) { arrived.append(entry) }
                            lastError = nil
                        case .failure(let error):
                            switch EncryptionFailure(error) {
                            case .wrongPassword:
                                lastError = EncryptionFailure.wrongPassword.message
                                continue
                            case .locked:
                                lastError = EncryptedArchiveHelper.ValidationError.empty.message
                                continue
                            case .weakPassword, .other:
                                failed.append(item.name)
                            }
                        }
                        break
                    }
                }
                if checksDuplicate {
                    existingByFolder[target, default: []].formUnion(Self.candidateNames(for: item.url))
                }
                done += 1
                store.changed()
            }
            let summary = ImportSummary.make(
                app: app, folder: folder, notebooks: notebooks, files: files, exchange: exchange, failed: failed,
                skippedDuplicates: skippedDuplicates, skippedPassword: skippedPasswordArchives
            )
            finish(summary, library: backend, store: store, onFinish: onFinish)
        }
    }

    /// The folder for `sub` (a folder inside a picked backup folder) in
    /// `top`, made once.
    private static func folder(_ sub: String, in top: String, made: inout [String: String], backend: LibraryBackend) -> String {
        if let done = made[sub] { return done }
        var path = top
        var key = ""
        for part in sub.split(separator: "/").map(String.init) {
            key = key.isEmpty ? part : key + "/" + part
            if let done = made[key] {
                path = done
                continue
            }
            guard let folder = try? backend.createFolder(in: path, name: part) else { return path }
            path = folder.path
            made[key] = path
        }
        return path
    }

    private func finish(_ summary: ImportSummary, library: LibraryBackend, store: LibraryStore, onFinish: @escaping (ImportSummary) -> Void) {
        if summary.count > 0 { GetStarted.markImported() }
        if choices.recognizeNow {
            // The new notebooks go to the front of the handwriting queue.
            let inks = arrived.filter { $0.kind == .notebook }.map(\.path)
            HandwritingQueue.shared.libraryChanged()
            HandwritingQueue.shared.setOpen(inks, window: "import")
        }
        if LumenImport.isOn { ImportHistory.session(for: library).record(summary) }
        self.summary = summary
        onFinish(summary)
    }

    /// Reads OneNote notebooks from a signed-in Microsoft account. The
    /// progress counts pages; the account signs out when it is done.
    func startOneNote(_ session: OneNoteSession, notebooks ids: [String], store: LibraryStore, onFinish: @escaping (ImportSummary) -> Void) {
        guard let backend = store.backend else { return }
        readsAccount = true
        let parent = parent
        let choices = choices
        let box = UncheckedSendable(backend)
        let sessionBox = UncheckedSendable(session)
        Task { @MainActor in
            let job = Task.detached(priority: .userInitiated) {
                Result { try sessionBox.value.importNotebooks(ids, into: parent, library: box.value, choices: choices) }
            }
            // The page count, while the core reads.
            let watcher = Task { @MainActor in
                while !Task.isCancelled {
                    let p = session.progress()
                    if p.pages > 0 {
                        total = p.pages
                        done = p.pagesDone
                    }
                    try? await Task.sleep(for: .milliseconds(300))
                }
            }
            let result = await job.value
            watcher.cancel()
            let last = session.progress()
            total = max(total, last.pages)
            done = max(done, last.pagesDone)
            session.signOut()
            var exchange: [ImportReport] = []
            var failed: [String] = []
            switch result {
            case .success(let report):
                exchange.append(report)
                done = max(done, total)
                pages = report.notes + report.notebooks
                if let entry = try? backend.item(report.folder) { arrived.append(entry) }
            case .failure(let error):
                failed.append(error.localizedDescription)
            }
            store.changed()
            let summary = ImportSummary.make(
                app: app, folder: parent, notebooks: [], files: [], exchange: exchange, failed: failed
            )
            finish(summary, library: backend, store: store, onFinish: onFinish)
        }
    }
}

/// What opens the import sheet: the folder Import was opened in, or the
/// report of the last run (from the toast).
struct ImportSheetRequest: Identifiable {
    let id = UUID()
    var folder: String
}

extension LibraryStore {
    /// Opens the import sheet for `folder`.
    func openImport(into folder: String) {
        if importRun?.isFinished == true { importRun = nil }
        importSheet = ImportSheetRequest(folder: folder)
    }

    /// Reopens the import sheet for an import that is running or waiting on a choice in the background.
    func reopenImportProgress() {
        guard let run = importRun, !run.isFinished else { return }
        importSheet = ImportSheetRequest(folder: run.parent)
    }

    /// The toast after an import that finished with the sheet closed.
    func importFinishedInBackground(_ summary: ImportSummary, folder: String) {
        withInkAnimation(Tokens.Motion.toast) {
            toast = LibraryToast(message: summary.toastMessage, actionTitle: L10n.tr("View report")) { [weak self] in
                self?.importSheet = ImportSheetRequest(folder: folder)
            }
        }
    }
}
