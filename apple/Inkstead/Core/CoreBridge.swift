// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UIKit

#if canImport(InksteadCore)
import InksteadCore
#endif

/// The entry point to the Rust core.
///
/// The core comes in as the UniFFI-generated module `InksteadCore`. Until that
/// framework is linked (see apple/README.md), the app falls back to the
/// in-memory stub in StubCore.swift, so it builds and runs without the core.
/// CoreAdapter.swift is the only other file that touches the generated types.
enum CoreBridge {
    static let stubVersion = "not linked"

    static var isLinked: Bool {
        #if canImport(InksteadCore)
        return true
        #else
        return false
        #endif
    }

    /// The core's version string, shown in Settings › About.
    static func version() -> String {
        #if canImport(InksteadCore)
        return InksteadCore.coreVersion()
        #else
        return stubVersion
        #endif
    }

    // MARK: Opening

    private final class WeakBackend {
        weak var backend: LibraryBackend?
        init(_ backend: LibraryBackend) { self.backend = backend }
    }

    /// Libraries that are open, by folder. Every window shares one backend
    /// per folder, so one sync engine runs per library.
    private static var open: [String: WeakBackend] = [:]
    private static let openLock = NSLock()

    /// Opens the library folder at `path` with the core, or the shared
    /// in-memory stub library when the core is not linked. A library that is
    /// already open is returned as it is.
    static func openLibrary(path: String) throws -> LibraryBackend {
        #if canImport(InksteadCore)
        openLock.lock()
        defer { openLock.unlock() }
        if let backend = open[path]?.backend { return backend }
        PDFiumLocator.export()
        let backend = try CoreLibraryBackend(
            path: path, appDataDir: SyncIdentity.appDataURL.path(percentEncoded: false), deviceID: SyncIdentity.deviceID
        )
        open[path] = WeakBackend(backend)
        return backend
        #else
        return StubLibraryBackend.shared
        #endif
    }

    /// Joins the library of another device into the empty folder `path`
    /// (SYN-06). `offer` is the QR payload or the typed code. Waits for the
    /// network: call it off the main thread.
    static func joinLibrary(offer: String, serverURL: String?, path: String) throws -> LibraryBackend {
        #if canImport(InksteadCore)
        let backend = try CoreSync.joinLibrary(
            offer: offer, serverURL: serverURL, targetDir: path, appDataDir: SyncIdentity.appDataURL.path(percentEncoded: false),
            deviceName: SyncIdentity.deviceName, platform: SyncIdentity.platform
        )
        register(backend, path: path)
        return backend
        #else
        let stub = StubLibraryBackend.shared
        _ = try stub.enableSync(serverURL: serverURL ?? "https://sync.example.org", deviceName: SyncIdentity.deviceName, platform: SyncIdentity.platform)
        return stub
        #endif
    }

    /// Restores the library from the server with the recovery code (SYN-08)
    /// into the empty folder `path`. Waits for the network.
    static func recoverLibrary(recoveryCode: String, serverURL: String, path: String) throws -> LibraryBackend {
        #if canImport(InksteadCore)
        let backend = try CoreSync.recoverLibrary(
            recoveryCode: recoveryCode, serverURL: serverURL, targetDir: path, appDataDir: SyncIdentity.appDataURL.path(percentEncoded: false),
            deviceName: SyncIdentity.deviceName, platform: SyncIdentity.platform
        )
        register(backend, path: path)
        return backend
        #else
        let stub = StubLibraryBackend.shared
        _ = try stub.enableSync(serverURL: serverURL, deviceName: SyncIdentity.deviceName, platform: SyncIdentity.platform)
        return stub
        #endif
    }

    private static func register(_ backend: LibraryBackend, path: String) {
        openLock.lock()
        open[path] = WeakBackend(backend)
        openLock.unlock()
    }

    /// Forgets an open library before its folder is reused.
    static func forget(path: String) {
        openLock.lock()
        open[path] = nil
        openLock.unlock()
    }

    /// The notebooks in the library folder at `path`. Empty when the library
    /// can't be opened.
    static func listNotebooks(libraryPath: String) -> [NotebookItem] {
        guard let library = try? openLibrary(path: libraryPath) else { return [] }
        return (try? library.listNotebooks()) ?? []
    }
}

/// Who this device is to the sync core: its id, name and platform, and the
/// app-private folder for its keys.
enum SyncIdentity {
    private static let deviceIDKey = "sync.deviceId"
    private static let deviceNameKey = "sync.deviceName"

    /// Made once per installation and kept in the app's preferences.
    static var deviceID: String {
        let defaults = UserDefaults.standard
        if let stored = defaults.string(forKey: deviceIDKey), !stored.isEmpty { return stored }
        #if canImport(InksteadCore)
        let id = CoreSync.newDeviceID()
        #else
        let id = "d-" + UUID().uuidString.lowercased()
        #endif
        defaults.set(id, forKey: deviceIDKey)
        return id
    }

    /// The name other devices see. Starts as the system's name for the device.
    static var deviceName: String {
        get {
            let stored = UserDefaults.standard.string(forKey: deviceNameKey)?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let stored, !stored.isEmpty { return stored }
            return MainThread.sync { UIDevice.current.name }
        }
        set {
            UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: deviceNameKey)
        }
    }

    /// "ipados" or "ios", as the core expects.
    static var platform: String {
        MainThread.sync { UIDevice.current.userInterfaceIdiom == .pad ? "ipados" : "ios" }
    }

    /// Device keys live here, never in the library: Application Support,
    /// left out of backups. Moving them into the Keychain is still open.
    static var appDataURL: URL {
        var url = URL.applicationSupportDirectory.appendingPathComponent("Sync", isDirectory: true)
        let manager = FileManager.default
        if !manager.fileExists(atPath: url.path(percentEncoded: false)) {
            try? manager.createDirectory(at: url, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
        }
        return url
    }
}

/// Reads UIKit values from any thread.
enum MainThread {
    static func sync<T: Sendable>(_ body: @MainActor () -> T) -> T {
        if Thread.isMainThread { return MainActor.assumeIsolated { body() } }
        return DispatchQueue.main.sync { MainActor.assumeIsolated { body() } }
    }
}
