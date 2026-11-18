// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// A library in a folder another app syncs (M8): iCloud Drive, Google Drive,
// OneDrive or any File Provider folder the person picks, and the app's own
// iCloud container for iCloud sync. See docs/cloud-folders.md.

/// What the core says about a library in a cloud folder after a scan.
struct CloudFolderInfo: Equatable {
    /// Library paths of files the provider has not brought to this iPad yet.
    var notLocal: [String] = []
    /// Library paths that changed outside and wait to settle.
    var waiting: [String] = []

    static let empty = CloudFolderInfo()
}

/// A device that writes to the library's cloud folder (#176), as the core
/// reads it from the device's own folder in `.inkstead/crdt/`.
struct CloudFolderDevice: Identifiable, Equatable {
    var id: String
    /// Empty until that device wrote its name.
    var name: String
    /// "ipados", "ios", "android" or "harmonyos"; empty when unknown.
    var platform: String
    /// When it last wrote to the library, Unix ms; 0 when never.
    var lastWriteMs: Int64
    var isThisDevice: Bool
}

/// A library opened in cloud folder mode. Both the core adapter and the stub
/// have it; reach it through `LibraryBackend.cloudFolder`. Every method may
/// be called from a background thread.
protocol CloudFolderBackend: AnyObject {
    var isCloudFolder: Bool { get }
    /// Reads other devices' changes and the folder. Call it inside a
    /// coordinated read of the folder.
    func rescan() throws -> CloudFolderInfo
    /// The devices that write to the folder: this device first, then the
    /// one that wrote last (#176).
    func cloudDevices() throws -> [CloudFolderDevice]
    /// Tells the other devices this device's name and platform. Call it
    /// when the library opens and when the name changes; an unchanged name
    /// isn't written again.
    func setDeviceInfo(name: String, platform: String) throws
}

extension LibraryBackend {
    var cloudFolder: CloudFolderBackend? { self as? CloudFolderBackend }
}

/// Where the library is: the app's Documents folder (the default, "On My
/// iPad › Inkstead" in Files) or a folder the person picked.
struct LibraryFolder: Codable, Equatable {
    /// A bookmark of the picked folder; resolving it gives access again.
    var bookmark: Data
    /// The folder's name.
    var name: String
    /// "iCloud Drive" when known; other File Provider folders don't say.
    var provider: String?
    /// Names the search index folder of this library.
    var id: String
    /// A library made inside the picked folder ("New library in a folder…"):
    /// its name below the bookmarked folder.
    var subpath: String?
}

enum LibraryPlace {
    private static let key = "library.folder"

    /// The picked folder, or nil for the library on this iPad.
    static var folder: LibraryFolder? {
        get {
            guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
            return try? JSONDecoder().decode(LibraryFolder.self, from: data)
        }
        set {
            if let newValue, let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
    }

    /// The library on this iPad.
    static var deviceURL: URL { URL.documentsDirectory }

    /// The folder with its security scope opened, kept for as long as the
    /// app runs. Nil when the bookmark no longer resolves (the folder was
    /// deleted, the provider signed out, or access was taken away).
    static func resolve(_ folder: LibraryFolder) -> URL? {
        guard let url = resolveBookmark(folder) else { return nil }
        guard let subpath = folder.subpath, !subpath.isEmpty else { return url }
        return url.appendingPathComponent(subpath, isDirectory: true)
    }

    private static func resolveBookmark(_ folder: LibraryFolder) -> URL? {
        lock.lock()
        defer { lock.unlock() }
        if let open = opened, open.bookmark == folder.bookmark { return open.url }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: folder.bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
        else { return nil }
        guard url.startAccessingSecurityScopedResource() else { return nil }
        opened?.url.stopAccessingSecurityScopedResource()
        opened = (folder.bookmark, url)
        if stale, let fresh = try? url.bookmarkData() {
            var renewed = folder
            renewed.bookmark = fresh
            Self.folder = renewed
            opened = (fresh, url)
        }
        return url
    }

    /// Remembers a folder from the document picker (its URL is security
    /// scoped). Throws when it can't be bookmarked.
    /// With `subpath`, the library is that folder inside the picked one.
    static func make(from url: URL, subpath: String? = nil) throws -> LibraryFolder {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let bookmark = try url.bookmarkData()
        let inICloud = FileManager.default.isUbiquitousItem(at: url)
        return LibraryFolder(
            bookmark: bookmark, name: subpath ?? url.lastPathComponent, provider: inICloud ? "iCloud Drive" : nil,
            id: UUID().uuidString.lowercased(), subpath: subpath
        )
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var opened: (bookmark: Data, url: URL)?
}

/// The app's iCloud container (M8). Its `Sync` folder carries iCloud sync;
/// its `Documents` folder shows in iCloud Drive as "Inkstead". The container
/// id comes from the build (`INKSTEAD_ICLOUD_CONTAINER`, Info.plist key
/// `InksteadICloudContainer`); without it iCloud shows as not configured.
enum ICloudContainer {
    static let infoKey = "InksteadICloudContainer"

    static var identifier: String {
        #if DEBUG
        if testFolder != nil { return "test" }
        #endif
        let raw = (Bundle.main.object(forInfoDictionaryKey: infoKey) as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return raw.hasPrefix("$(") || raw.hasPrefix("${") ? "" : raw
    }

    static var isConfigured: Bool { !identifier.isEmpty }

    /// An iCloud account is signed in on this device.
    static var isSignedIn: Bool {
        #if DEBUG
        if testFolder != nil { return true }
        #endif
        return FileManager.default.ubiquityIdentityToken != nil
    }

    /// The container on this device. May wait the first time: call it off
    /// the main thread.
    static func containerURL() -> URL? {
        #if DEBUG
        if let testFolder { return testFolder }
        #endif
        guard isConfigured else { return nil }
        return FileManager.default.url(forUbiquityContainerIdentifier: identifier)
    }

    /// Where iCloud sync keeps its encrypted files; not shown in iCloud Drive.
    static func syncFolder() -> URL? {
        containerURL()?.appendingPathComponent("Sync", isDirectory: true)
    }

    #if DEBUG
    /// Test builds can stand in a plain folder for the container
    /// (`-icloud.testFolder <path>`), so the screens can be tried in the
    /// simulator without an iCloud account.
    static var testFolder: URL? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-icloud.testFolder"), i + 1 < args.count else { return nil }
        return URL(fileURLWithPath: args[i + 1], isDirectory: true)
    }
    #endif
}
