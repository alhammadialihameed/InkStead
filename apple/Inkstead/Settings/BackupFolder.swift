// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Where backups go when they go to a folder (SYN-19): Inkstead's folder in
/// iCloud Drive, or a folder picked in Files (another provider, a USB
/// drive). A picked folder is kept as a bookmark, opened for each backup,
/// so scheduled backups in the background reach it too.
enum BackupFolder {
    private static let bookmarkKey = "backup.folderBookmark"

    /// iCloud Drive › Inkstead › Backups; nil without iCloud on this device.
    static var iCloudDrive: URL? {
        guard ICloudContainer.isAvailable else { return nil }
        return ICloudContainer.containerURL()?
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent("Backups", isDirectory: true)
    }

    /// Keeps a folder from the document picker (security scoped) for later
    /// backups; its path goes to the core.
    static func remember(_ url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        UserDefaults.standard.set(try url.bookmarkData(), forKey: bookmarkKey)
    }

    /// A folder that needs no bookmark (iCloud Drive) replaces a picked one.
    static func forget() {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
    }

    /// Runs `body` with the picked folder open, when backups go to one.
    static func withAccess<T>(_ config: BackupConfig, _ body: () throws -> T) rethrows -> T {
        try withAccess(config, defaults: .standard, open: { openBookmark($0) }, body: body)
    }

    /// `withAccess` with the preferences and what opens the kept bookmark; the tests pass their own.
    static func withAccess<T>(
        _ config: BackupConfig, defaults: UserDefaults, open: (Data) -> URL?, body: () throws -> T
    ) rethrows -> T {
        guard config.isFolder, let data = ProtectedSettings.data(bookmarkKey, in: defaults), let url = open(data)
        else { return try body() }
        defer { url.stopAccessingSecurityScopedResource() }
        return try body()
    }

    /// The bookmark's folder with its access started; a bookmark that has gone stale is kept anew.
    private static func openBookmark(_ data: Data) -> URL? {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale),
              url.startAccessingSecurityScopedResource()
        else { return nil }
        if stale, let fresh = try? url.bookmarkData() {
            UserDefaults.standard.set(fresh, forKey: bookmarkKey)
        }
        return url
    }

    /// The name Settings shows for a picked folder: "iCloud Drive › Backups"
    /// when iCloud keeps it, else the folder's own name.
    static func label(for url: URL) -> String {
        FileManager.default.isUbiquitousItem(at: url) ? "iCloud Drive › \(url.lastPathComponent)" : url.lastPathComponent
    }
}
