// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
#if canImport(InksteadCore)
import InksteadCore
#endif

/// What a waiting photo or scan was meant for.
enum CaptureDraftTarget: Codable, Equatable {
    /// Quick capture "Photo" on Today: a new notebook with the photo.
    case today
    /// The editor's camera: this notebook, on this page when it still exists.
    case notebook(id: String, pageID: String?)
    /// The document scanner, started in a folder of the library or in a notebook.
    case scan(folder: String, notebookID: String?)
}

/// One scanned page in a draft: its picture file and the changes made to it.
struct ScanPageDraft: Codable, Equatable {
    let id: UUID
    let file: String
    var found: ScanQuad?
    var quad: ScanQuad
    var crop: ScanCropKind
    var turns: Int
    var filter: ScanFilter
}

/// A photo or a scan that isn't in a note yet.
struct CaptureDraftRecord: Codable, Equatable, Identifiable {
    let id: UUID
    /// The library it belongs to (`encryptionLibraryID`). It's never offered in another one.
    let libraryID: String
    let target: CaptureDraftTarget
    let created: Date
    /// A photo's one picture file.
    var file: String?
    var ext: String
    /// A scan's pages, in order.
    var pages: [ScanPageDraft]
    /// A notebook that was made for this photo, but the photo isn't in it yet: its path, and its id, which stays the
    /// same when the notebook is renamed or moved.
    var madeNotebookPath: String?
    var madeNotebookID: String?

    var isScan: Bool {
        if case .scan = target { return true }
        return false
    }
}

/// Photos and scans that wait until they're safely in a note.
///
/// Each draft is a folder of its own in Application Support, with complete file protection and excluded from backups.
/// It's never in the library, never synced and never logged. Nothing here expires or is removed on its own: a draft
/// goes only after its save into a note is proven (`finish`), or when the person removes it (`remove`), and never while
/// its save is running.
///
/// A library with encryption set up gets no draft at all: the photo then stays in memory only, as before, and the person
/// is told. It gets an encrypted draft once that design exists.
@MainActor
final class CaptureDrafts {
    static let shared = CaptureDrafts(folder: defaultFolder)

    static var defaultFolder: URL {
        URL.applicationSupportDirectory.appendingPathComponent("Capture drafts", isDirectory: true)
    }

    let folder: URL
    /// Drafts whose save is running: they can't be removed meanwhile.
    private(set) var saving: Set<UUID> = []

    init(folder: URL) {
        self.folder = folder
    }

    enum Failure: LocalizedError {
        case missing, saving

        var errorDescription: String? {
            switch self {
            case .missing: CaptureDraftsL10n.tr("This waiting item can't be found.")
            case .saving: CaptureDraftsL10n.tr("This item is being added to a note. Try again in a moment.")
            }
        }
    }

    /// Whether a plain draft may be kept for this library: only when its encryption setting reads as not set up. When it
    /// is set up, or can't be read, nothing is kept, so nothing is less protected than before.
    static func mayKeep(library: LibraryBackend) -> Bool {
        guard let info = try? library.checkedEncryptionInfo() else { return false }
        return !info.isSetUp
    }

    // MARK: Writing

    /// Keeps a photo before anything else happens to it. Returns the draft's id.
    func keepPhoto(_ data: Data, ext: String, libraryID: String, target: CaptureDraftTarget, now: Date = .now) throws -> UUID {
        let id = UUID()
        let dir = try makeDraftFolder(id)
        let file = "photo." + ext
        try data.write(to: dir.appendingPathComponent(file), options: [.atomic, .completeFileProtection])
        let record = CaptureDraftRecord(id: id, libraryID: libraryID, target: target, created: now, file: file, ext: ext, pages: [],
                                        madeNotebookPath: nil)
        try write(record)
        return id
    }

    /// A new, empty scan draft. Its pages follow with `keepScanPicture` and `setScanPages`.
    func startScan(libraryID: String, target: CaptureDraftTarget, now: Date = .now) throws -> UUID {
        let id = UUID()
        _ = try makeDraftFolder(id)
        try write(CaptureDraftRecord(id: id, libraryID: libraryID, target: target, created: now, file: nil, ext: "jpg", pages: [],
                                     madeNotebookPath: nil))
        return id
    }

    /// Keeps one scanned picture. Pictures stay until the whole draft goes, so Undo of a deleted page still has it.
    func keepScanPicture(_ jpeg: Data, page: UUID, in id: UUID) throws -> String {
        let file = page.uuidString + ".jpg"
        let url = draftFolder(id).appendingPathComponent(file)
        if !FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
            try jpeg.write(to: url, options: [.atomic, .completeFileProtection])
        }
        return file
    }

    /// The scan's pages as they are now, in order, with their changes.
    func setScanPages(_ pages: [ScanPageDraft], in id: UUID) throws {
        guard var record = record(id) else { throw Failure.missing }
        record.pages = pages
        try write(record)
    }

    /// The notebook made for a photo that isn't in it yet, so a retry adds it there instead of making another one.
    func setMadeNotebook(_ path: String, notebookID: String? = nil, for id: UUID) throws {
        guard var record = record(id) else { throw Failure.missing }
        record.madeNotebookPath = path
        record.madeNotebookID = notebookID
        try write(record)
    }

    // MARK: Reading

    func record(_ id: UUID) -> CaptureDraftRecord? {
        guard let data = try? Data(contentsOf: recordURL(id)) else { return nil }
        return try? JSONDecoder().decode(CaptureDraftRecord.self, from: data)
    }

    /// Every readable draft, oldest first; with `libraryID`, only that library's. A draft that can't be read is left
    /// alone, never removed.
    func all(libraryID: String? = nil) -> [CaptureDraftRecord] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        return names.compactMap(UUID.init(uuidString:)).compactMap(record)
            .filter { libraryID == nil || $0.libraryID == libraryID }
            .sorted { $0.created < $1.created }
    }

    /// Drafts whose record can't be read. They're never hidden or removed on their own: the list shows them, and the
    /// person may remove them after a question.
    func unreadable() -> [UUID] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        return names.compactMap(UUID.init(uuidString:)).filter { record($0) == nil }.sorted { $0.uuidString < $1.uuidString }
    }

    func data(_ file: String, in id: UUID) throws -> Data {
        try Data(contentsOf: draftFolder(id).appendingPathComponent(file))
    }

    // MARK: Saving and removing

    /// Marks a draft whose save into a note is running, so it can't be removed meanwhile.
    func beginSaving(_ id: UUID) {
        saving.insert(id)
    }

    /// The save ended without proof: the draft stays.
    func endSaving(_ id: UUID) {
        saving.remove(id)
    }

    /// The save into a note is proven: the draft goes.
    func finish(_ id: UUID) {
        saving.remove(id)
        try? FileManager.default.removeItem(at: draftFolder(id))
    }

    /// The person removes a waiting item, after confirming that it isn't in any note yet. Never while it's being saved.
    func remove(_ id: UUID) throws {
        guard !saving.contains(id) else { throw Failure.saving }
        guard FileManager.default.fileExists(atPath: draftFolder(id).path(percentEncoded: false)) else { throw Failure.missing }
        try FileManager.default.removeItem(at: draftFolder(id))
    }

    // MARK: Files

    func draftFolder(_ id: UUID) -> URL {
        folder.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    private func recordURL(_ id: UUID) -> URL {
        draftFolder(id).appendingPathComponent("draft.json")
    }

    private func makeDraftFolder(_ id: UUID) throws -> URL {
        let manager = FileManager.default
        let protection: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.complete]
        if !manager.fileExists(atPath: folder.path(percentEncoded: false)) {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: protection)
            var root = folder
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try root.setResourceValues(values)
        }
        let dir = draftFolder(id)
        try manager.createDirectory(at: dir, withIntermediateDirectories: false, attributes: protection)
        return dir
    }

    private func write(_ record: CaptureDraftRecord) throws {
        let data = try JSONEncoder().encode(record)
        try data.write(to: recordURL(record.id), options: [.atomic, .completeFileProtection])
    }
}

/// Where a camera keeps its photo before the camera closes: nil keeps it in memory only.
struct CaptureDraftContext: Equatable {
    let libraryID: String
    let target: CaptureDraftTarget

    /// A context for `library`, or nil when no plain draft may be kept there.
    @MainActor
    static func make(library: LibraryBackend?, target: CaptureDraftTarget) -> CaptureDraftContext? {
        guard let library, CaptureDrafts.mayKeep(library: library) else { return nil }
        return CaptureDraftContext(libraryID: library.encryptionLibraryID, target: target)
    }
}

/// A photo from the camera, with its draft when one was kept.
struct CapturedPhoto {
    let data: Data
    let ext: String
    let draftID: UUID?
}

enum CaptureDraftsL10n {
    static let table = "Knowledge"

    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: table)
    }
}

/// Notebooks open in an editor now, by id. Their pages may only be written through that editor: another copy of the
/// notebook would have its page written over by the editor's next save.
final class OpenNotebooks: @unchecked Sendable {
    static let shared = OpenNotebooks()

    private let lock = NSLock()
    private var counts: [String: Int] = [:]

    func opened(_ id: String) {
        lock.lock()
        defer { lock.unlock() }
        counts[id, default: 0] += 1
    }

    func closed(_ id: String) {
        lock.lock()
        defer { lock.unlock() }
        let left = (counts[id] ?? 1) - 1
        counts[id] = left > 0 ? left : nil
    }

    func isOpen(_ id: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return counts[id] != nil
    }

    /// Counts `id` as open for as long as the token lives. Only a token that was made gives the count back, so an
    /// editor whose setup failed before it opened never lowers another editor's count.
    final class Token {
        private let id: String
        private let registry: OpenNotebooks

        init(_ id: String, in registry: OpenNotebooks = .shared) {
            self.id = id
            self.registry = registry
            registry.opened(id)
        }

        deinit {
            registry.closed(id)
        }
    }
}

extension Error {
    /// The thing asked for isn't there (deleted, or never was): not a read that failed.
    var isNotFound: Bool {
        #if canImport(InksteadCore)
        if let error = self as? InksteadError, case .NotFound = error { return true }
        #endif
        if case StubError.notFound = self { return true }
        return false
    }
}
