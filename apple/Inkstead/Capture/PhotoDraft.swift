// SPDX-License-Identifier: GPL-3.0-or-later

import CryptoKit
import Foundation

/// A photo that was just taken and isn't in a saved note yet (#1223).
///
/// The camera's photo exists nowhere else. It waits here, on this device only, until the page with it is written:
/// when adding it fails, or the app closes first, it goes into its note the next time. As with a scan
/// (`ScanDraft`), the folder says nothing about the library; the photo's own quick note is the only path stored with it.
struct PhotoDraft: Equatable {
    enum Target: Equatable {
        /// Quick capture on Today: a new notebook with the photo.
        case today
        /// The camera in the notebook with this id.
        case notebook(String)
    }

    private struct Record: Codable {
        let ext: String
        /// The notebook that was made for a photo of Today: its id and where it was made.
        var notebookID: String?
        var notebookPath: String?
        /// How often it was taken up again. A picture that ends the app each time must not keep a notebook shut.
        var tries = 0
    }

    /// After this many times it stays on the device but isn't added by itself any more.
    static let maxTries = 3

    private let record: URL
    private var picture: URL { record.deletingPathExtension().appendingPathExtension("photo") }

    // MARK: Keeping

    /// Writes the photo down. Nil when that is not possible (a library without a folder, a full disk): it is then
    /// added without a draft, as good as it goes.
    static func keep(_ data: Data, ext: String, for target: Target, library: LibraryBackend, root: URL? = nil) -> PhotoDraft? {
        guard var folder = folder(for: target, library: library, root: root) else { return nil }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                    attributes: [.protectionKey: FileProtectionType.complete])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            let draft = PhotoDraft(record: folder.appendingPathComponent(UUID().uuidString + ".json"))
            // The picture first: a record always has its picture.
            try data.write(to: draft.picture, options: [.atomic, .completeFileProtection])
            try draft.write(Record(ext: ext))
            return draft
        } catch {
            return nil
        }
    }

    /// The page with the photo is saved, or the photo can't be read at all.
    func remove() {
        try? FileManager.default.removeItem(at: record)
        try? FileManager.default.removeItem(at: picture)
    }

    // MARK: Taking up again

    /// The photos that still wait for `target`, the oldest first.
    static func waiting(for target: Target, library: LibraryBackend, root: URL? = nil) -> [PhotoDraft] {
        guard let folder = folder(for: target, library: library, root: root),
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])
        else { return [] }
        func made(_ url: URL) -> Date { (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast }
        return files.filter { $0.pathExtension == "json" }
            .map { (PhotoDraft(record: $0), made(PhotoDraft(record: $0).picture)) }
            .sorted { $0.1 < $1.1 }
            .map(\.0)
    }

    /// The photo, counted as one more try. Nil when it can't be read now or was tried too often.
    func takeUp() -> (data: Data, ext: String)? {
        guard var record = read(), record.tries < Self.maxTries, let data = try? Data(contentsOf: picture) else { return nil }
        record.tries += 1
        guard (try? write(record)) != nil else { return nil }
        return (data, record.ext)
    }

    /// The notebook made for a photo of Today, when it is still where it was made: a second try goes in there.
    func notebook(in library: LibraryBackend) -> LibraryEntry? {
        guard let record = read(), let id = record.notebookID, let path = record.notebookPath,
              let entry = try? library.item(path), entry.notebookID == id else { return nil }
        return entry
    }

    func setNotebook(_ entry: LibraryEntry) {
        guard var record = read() else { return }
        record.notebookID = entry.notebookID
        record.notebookPath = entry.path
        try? write(record)
    }

    private func read() -> Record? {
        (try? Data(contentsOf: record)).flatMap { try? JSONDecoder().decode(Record.self, from: $0) }
    }

    private func write(_ value: Record) throws {
        try JSONEncoder().encode(value).write(to: record, options: [.atomic, .completeFileProtection])
    }

    // MARK: Place

    private static func folder(for target: Target, library: LibraryBackend, root: URL?) -> URL? {
        // Only tests name a folder; the in-memory library has none of its own.
        guard let url = library.fileURL(for: "") ?? root else { return nil }
        // The app's own folder gets a new path with an update.
        let home = NSHomeDirectory() + "/"
        var path = url.standardizedFileURL.path(percentEncoded: false)
        if path.hasPrefix(home) { path.removeFirst(home.count) }
        if case .notebook(let id) = target { path += "\u{0}" + id }
        let key = SHA256.hash(data: Data(path.utf8)).map { String(format: "%02x", $0) }.joined()
        let base = root ?? URL.applicationSupportDirectory.appendingPathComponent("PhotoRecovery", isDirectory: true)
        return base.appendingPathComponent(key, isDirectory: true)
    }
}
