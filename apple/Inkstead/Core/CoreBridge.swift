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

    #if canImport(InksteadCore)
    /// Gives the core the app's own PDFium, once, before the first library opens: the core keeps the PDFium it loads
    /// until the app quits. Nil when the build has none.
    private static let preparePDFium: Void = {
        PDFiumLocator.dropOutsideValue()
        PDFiumLocator.handOffLibraryPath(in: Bundle.main.privateFrameworksURL, to: setPdfiumLibraryPath)
    }()
    #endif

    /// Opens the library folder at `path` with the core, or the shared
    /// in-memory stub library when the core is not linked. A library that is
    /// already open is returned as it is.
    /// `cloudFolder`: the folder is synced by a provider (M8).
    static func openLibrary(path: String, cloudFolder: Bool = false) throws -> LibraryBackend {
        #if canImport(InksteadCore)
        openLock.lock()
        defer { openLock.unlock() }
        if let backend = open[path]?.backend { return backend }
        _ = preparePDFium
        let backend = try CoreLibraryBackend(
            path: path, appDataDir: SyncIdentity.appDataURL.path(percentEncoded: false), deviceID: SyncIdentity.deviceID,
            cloudFolder: cloudFolder
        )
        open[path] = WeakBackend(backend)
        return backend
        #else
        return StubLibraryBackend.shared
        #endif
    }

    /// Starts joining the library of another device into the empty folder
    /// `path` (SYN-06). `offer` is the QR payload or the typed code. Waits for
    /// the network: call it off the main thread. The join is done once the
    /// other device added this one and `finish` returned.
    /// Whether `word` is one of the six pairing words (SYN-06 step 10). The
    /// stub takes any word of 3 to 5 letters.
    static func isPairingWord(_ word: String) -> Bool {
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
        #if canImport(InksteadCore)
        return InksteadCore.isPairingWord(word: trimmed)
        #else
        let letters = trimmed.filter(\.isLetter)
        return (3...5).contains(letters.count) && letters.count == trimmed.filter { $0 != "-" }.count
        #endif
    }

    /// Deterministic cryptographic fingerprint of a device's public key (SYN-07):
    /// 6 groups of 4 uppercase hex characters.
    static func deviceFingerprint(_ deviceID: String) throws -> String {
        #if canImport(InksteadCore)
        return try CoreSync.deviceFingerprint(deviceID)
        #else
        let trimmed = deviceID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw StubError.invalid("empty device id") }
        return StubLibraryBackend.stubFingerprint(for: trimmed)
        #endif
    }

    static func startJoin(offer: String, serverURL: String?, path: String, deviceName: String) throws -> PendingJoin {
        #if canImport(InksteadCore)
        _ = preparePDFium
        let pending = try CoreSync.startJoin(
            offer: offer, serverURL: serverURL, targetDir: path, appDataDir: SyncIdentity.appDataURL.path(percentEncoded: false),
            deviceName: deviceName, platform: SyncIdentity.platform
        )
        return RegisteringJoin(pending, path: path)
        #else
        return try StubLibraryBackend.startJoin(offer: offer, serverURL: serverURL, deviceName: deviceName, platform: SyncIdentity.platform)
        #endif
    }

    /// Keeps the joined library as the open one for its folder.
    final class RegisteringJoin: PendingJoin, @unchecked Sendable {
        private let pending: PendingJoin
        private let path: String

        init(_ pending: PendingJoin, path: String) {
            self.pending = pending
            self.path = path
        }

        var confirmCode: String { pending.confirmCode }

        func finish() throws -> LibraryBackend {
            let backend = try pending.finish()
            CoreBridge.register(backend, path: path)
            return backend
        }

        func cancel() {
            pending.cancel()
        }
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

    static func register(_ backend: LibraryBackend, path: String) {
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

    /// A name for the other version of a file a provider kept two of.
    static func conflictCopyName(path: String, deviceName: String, at date: Date) -> String {
        let ms = Int64(date.timeIntervalSince1970 * 1000)
        #if canImport(InksteadCore)
        return CoreSync.conflictCopyName(path: path, deviceName: deviceName, atMs: ms)
        #else
        let url = URL(fileURLWithPath: path)
        let ext = url.pathExtension.isEmpty ? "" : "." + url.pathExtension
        let stem = url.deletingPathExtension().lastPathComponent
        let dir = (path as NSString).deletingLastPathComponent
        let name = "\(stem) (conflict \(deviceName))\(ext)"
        return dir.isEmpty ? name : dir + "/" + name
        #endif
    }

    /// Notes, pages and the library's own files are rebuilt from the log and
    /// need no conflict copy.
    static func rebuiltFromLog(path: String) -> Bool {
        #if canImport(InksteadCore)
        return CoreSync.rebuiltFromLog(path: path)
        #else
        return path.hasPrefix(".inkstead/") || path.hasSuffix(".md") || path.hasSuffix(".inkj")
        #endif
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

    /// Made once per installation and kept beside the device keys, in the folder left out of backups
    /// (SYN-03). It used to be in the app's preferences, which a backup restores onto a new device: that device then
    /// wrote as the old one without its keys. `resolveDeviceID` moves it on this device only.
    static var deviceID: String { deviceID(in: appDataURL, defaults: .standard) }

    /// `deviceID` with its folder and the preferences; the tests pass their own.
    static func deviceID(in folder: URL, defaults: UserDefaults) -> String {
        let file = folder.appendingPathComponent(deviceIDFile)
        let stored = (try? String(contentsOf: file, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = resolveDeviceID(file: stored, preferences: ProtectedSettings.string(deviceIDKey, in: defaults),
                                       hasLocalState: hasLocalState(in: folder)) {
            #if canImport(InksteadCore)
            return CoreSync.newDeviceID()
            #else
            return "d-" + UUID().uuidString.lowercased()
            #endif
        }
        if resolved.write {
            try? resolved.id.write(to: file, atomically: true, encoding: .utf8)
        }
        // Never again in the preferences.
        if ProtectedSettings.contains(deviceIDKey, in: defaults) { defaults.removeObject(forKey: deviceIDKey) }
        return resolved.id
    }

    static let deviceIDFile = "device-id"

    /// The device id to use. Pure, for the tests.
    /// - `file`: the id kept beside the keys (never restored from a backup).
    /// - `preferences`: an id from an earlier version, in the preferences (a backup can carry it to another device).
    /// - `hasLocalState`: this installation already has its keys or caches, so an id in the preferences is its own.
    /// Returns the id and whether it must be written to the file.
    static func resolveDeviceID(file: String?, preferences: String?, hasLocalState: Bool,
                                make: () -> String) -> (id: String, write: Bool) {
        if let file, !file.isEmpty { return (file, false) }
        // An upgrade on the same device keeps its id; a restore onto a new device (no local state) gets its own.
        if let preferences, !preferences.isEmpty, hasLocalState { return (preferences, true) }
        return (make(), true)
    }

    /// The folder already holds this installation's keys or caches (anything besides the id file).
    private static func hasLocalState(in folder: URL) -> Bool {
        let items = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        return items.contains { $0 != deviceIDFile && !$0.hasPrefix(".") }
    }

    /// The name other devices see. Starts as the system's name for the device.
    static var deviceName: String {
        get {
            let stored = UserDefaults.standard.string(forKey: deviceNameKey)?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let stored, !stored.isEmpty { return stored }
            return MainThread.sync {
                defaultDeviceName(
                    name: UIDevice.current.name, model: UIDevice.current.model,
                    simulatorName: ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]
                )
            }
        }
        set {
            UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: deviceNameKey)
        }
    }

    /// A name that tells the devices apart. Since iOS 16 the system name is
    /// only the model ("iPad") unless the app has the entitlement for the
    /// name the person gave it; then the simulator's model name ("iPad Pro
    /// 13-inch (M4)") or "My iPad" is friendlier.
    static func defaultDeviceName(name: String, model: String, simulatorName: String?) -> String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty, name != model { return name }
        if let simulatorName = simulatorName?.trimmingCharacters(in: .whitespacesAndNewlines), !simulatorName.isEmpty {
            return simulatorName
        }
        let model = model.isEmpty ? "iPad" : model
        return L10n.tr("My \(model)")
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
        }
        // Every time, not only when made: a folder made by an earlier version may lack it. The keys, the device id,
        // the sync cache (crdt-cache.sqlite) and the models stay on this device (SYN-03, spec 08 privacy point 6).
        if (try? url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup) != true {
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
