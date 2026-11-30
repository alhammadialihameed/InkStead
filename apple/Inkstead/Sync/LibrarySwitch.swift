// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UIKit

/// Replaces the library on this device with one that comes from another
/// device (pairing, SYN-06), from the server (recovery code, SYN-08) or from
/// a backup (SYN-22).
///
/// The library is the app's Documents folder. The core joins into an empty
/// folder, so the current contents are first moved to "Earlier libraries" in
/// Application Support. After the join, the visible items come back into the
/// joined library in a folder "From this iPad", where they sync like any other
/// item. A restored backup is the whole library as it was, so nothing comes
/// back into it. The old `.inkstead` folder (its history and trash) stays in
/// Application Support and is never deleted by the app. If the join fails,
/// everything is moved back.
@MainActor
enum LibrarySwitch {
    enum Source: Sendable {
        /// A QR payload or typed code, with the server when the person gave
        /// one, and the name the other devices will see.
        case pairing(offer: String, serverURL: String?, deviceName: String)
        case recovery(code: String, serverURL: String)
        /// Through the person's own cloud (SYN-29), after signing in there.
        case cloud(service: CloudService, redirectURL: String)
        /// Through a folder provider: the app's iCloud container (M8).
        case folder(service: CloudService)
        /// A backup on the WebDAV server, as a new library (SYN-22); an
        /// encrypted one with its password or recovery code.
        case backup(config: BackupConfig, password: String, name: String, backupPassword: String?)
        /// Folder sync over WebDAV or Nextcloud (SYN-19).
        case webDav(WebDavCredentials)
    }

    /// The items at the top of the library that would come along: everything
    /// except an untouched starter notebook.
    static func localItems(in store: LibraryStore) -> [LibraryEntry] {
        guard let backend = store.backend else { return [] }
        let top = (try? backend.listFolder("", sort: SortSpec())) ?? []
        return top.filter { !StarterContent.isUntouchedStarter($0) }
    }

    /// Replaces the library. For a pairing or a join through the own cloud,
    /// `waiting` gets the join once it waits for the other device, to show
    /// its code and offer Cancel. The new library opens once `window` is unlocked; everything on disk is done before
    /// that wait, so quitting meanwhile leaves nothing behind.
    static func run(
        _ source: Source, store: LibraryStore, window: String, lock: AppLockController = .shared,
        waiting: (PendingJoin) -> Void = { _ in }
    ) async throws {
        try lock.requireUnlocked(in: window)
        guard CoreBridge.isLinked else {
            // The stub keeps its library in memory: nothing to move.
            let backend = try await join(source, path: "", waiting: waiting)
            await lock.unlocked(in: window)
            store.adopt(backend)
            store.refreshSyncStatus()
            return
        }
        // A joined, recovered or restored library always goes on this iPad,
        // never into a picked folder (M8), which other devices may share.
        let root = LibraryPlace.deviceURL
        let rootPath = root.path(percentEncoded: false)
        let keep: Set<String>
        if case .backup = source {
            keep = []
        } else if LibraryStore.isInFolder {
            keep = Set(((try? FileManager.default.contentsOfDirectory(atPath: rootPath)) ?? []).filter { !$0.hasPrefix(".") })
        } else {
            keep = Set(localItems(in: store).map(\.fileName))
        }
        let pickedFolder = LibraryPlace.folder

        store.backend?.pauseSync()
        store.isSwitchingLibrary = true
        NotificationCenter.default.post(name: LibraryStore.libraryWillChange, object: store)
        store.closeLibrary()
        CoreBridge.forget(path: rootPath)
        LibraryPlace.folder = nil

        let aside: URL
        do {
            aside = try moveAside(root)
        } catch {
            LibraryPlace.folder = pickedFolder
            finish(store, backend: nil)
            throw error
        }

        do {
            let backend = try await join(source, path: rootPath, waiting: waiting)
            try? FileManager.default.removeItem(at: LibraryStore.indexURL)
            let broughtBack = bringBack(keep, from: aside, into: root)
            StarterContent.forget()
            await lock.unlocked(in: window)
            finish(store, backend: backend)
            // The core picks up the items that came back when it rescans.
            if broughtBack { backend.resumeSync() }
        } catch {
            moveBack(aside, to: root)
            LibraryPlace.folder = pickedFolder
            finish(store, backend: nil)
            throw error
        }
    }

    /// Gets the library into `path`. The waiting for the network and for the
    /// other device happens off the main thread.
    private static func join(_ source: Source, path: String, waiting: (PendingJoin) -> Void) async throws -> LibraryBackend {
        switch source {
        case .pairing(let offer, let serverURL, let deviceName):
            SyncIdentity.deviceName = deviceName
            let pending = try await Task.detached(priority: .userInitiated) {
                try CoreBridge.startJoin(offer: offer, serverURL: serverURL, path: path, deviceName: deviceName)
            }.value
            return try await finishJoin(pending, waiting: waiting)
        case .recovery(let code, let serverURL):
            return try await Task.detached(priority: .userInitiated) {
                try UncheckedSendable(CoreBridge.recoverLibrary(recoveryCode: code, serverURL: serverURL, path: path))
            }.value.value
        case .cloud(let service, let redirectURL):
            let deviceName = SyncIdentity.deviceName
            let pending = try await Task.detached(priority: .userInitiated) {
                try CoreBridge.startJoinFromCloud(service, redirectURL: redirectURL, path: path, deviceName: deviceName)
            }.value
            return try await finishJoin(pending, waiting: waiting)
        case .folder(let service):
            let deviceName = SyncIdentity.deviceName
            let pending = try await Task.detached(priority: .userInitiated) {
                guard let folder = ICloudContainer.syncFolder() else { throw ICloudError.unavailable }
                return try CoreBridge.startJoinFromFolder(service, folder: folder.path(percentEncoded: false), path: path, deviceName: deviceName)
            }.value
            return try await finishJoin(pending, waiting: waiting)
        case .webDav(let credentials):
            let deviceName = SyncIdentity.deviceName
            let pending = try await Task.detached(priority: .userInitiated) {
                try CoreBridge.startJoinFromWebDav(credentials, path: path, deviceName: deviceName)
            }.value
            return try await finishJoin(pending, waiting: waiting)
        case .backup(let config, let password, let name, let backupPassword):
            return try await Task.detached(priority: .userInitiated) {
                try UncheckedSendable(CoreBridge.restoreBackup(config, password: password, name: name,
                                                               backupPassword: backupPassword, path: path))
            }.value.value
        }
    }

    /// Shows the join's code through `waiting`, then waits for the other
    /// device to add this one.
    private static func finishJoin(_ pending: PendingJoin, waiting: (PendingJoin) -> Void) async throws -> LibraryBackend {
        waiting(pending)
        // Leaving the screen ends the wait instead of leaving it for minutes.
        return try await withTaskCancellationHandler {
            try await Task.detached(priority: .userInitiated) {
                try UncheckedSendable(pending.finish())
            }.value.value
        } onCancel: {
            pending.cancel()
        }
    }

    /// "From this iPad": the folder the earlier items come back in.
    static var fromThisDeviceName: String {
        UIDevice.current.userInterfaceIdiom == .pad ? L10n.tr("From this iPad") : L10n.tr("From this iPhone")
    }

    private static func finish(_ store: LibraryStore, backend: LibraryBackend?) {
        store.isSwitchingLibrary = false
        store.adopt(backend)
        NotificationCenter.default.post(name: LibraryStore.libraryReplaced, object: store)
    }

    /// Where earlier contents of the library are kept.
    static var earlierLibrariesURL: URL {
        URL.applicationSupportDirectory.appendingPathComponent("Earlier libraries", isDirectory: true)
    }

    /// Moves everything in `root` into a new dated folder and returns it.
    private static func moveAside(_ root: URL) throws -> URL {
        let manager = FileManager.default
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let aside = earlierLibrariesURL.appendingPathComponent(stamp, isDirectory: true)
        try manager.createDirectory(at: aside, withIntermediateDirectories: true)
        let items = (try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        var moved: [URL] = []
        do {
            for item in items {
                let target = aside.appendingPathComponent(item.lastPathComponent)
                try manager.moveItem(at: item, to: target)
                moved.append(target)
            }
        } catch {
            for item in moved {
                try? manager.moveItem(at: item, to: root.appendingPathComponent(item.lastPathComponent))
            }
            throw error
        }
        return aside
    }

    /// Undoes `moveAside` after a failed join: clears what the core left and
    /// puts the old contents back.
    private static func moveBack(_ aside: URL, to root: URL) {
        let manager = FileManager.default
        for item in (try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] {
            try? manager.removeItem(at: item)
        }
        for item in (try? manager.contentsOfDirectory(at: aside, includingPropertiesForKeys: nil)) ?? [] {
            try? manager.moveItem(at: item, to: root.appendingPathComponent(item.lastPathComponent))
        }
        try? manager.removeItem(at: aside)
    }

    /// Moves the named items from `aside` into a new folder in `root`.
    /// Returns true when something came back.
    private static func bringBack(_ names: Set<String>, from aside: URL, into root: URL) -> Bool {
        guard !names.isEmpty else { return false }
        let manager = FileManager.default
        let folderName = uniqueName(fromThisDeviceName, in: root)
        let folder = root.appendingPathComponent(folderName, isDirectory: true)
        guard (try? manager.createDirectory(at: folder, withIntermediateDirectories: true)) != nil else { return false }
        var any = false
        for name in names {
            let source = aside.appendingPathComponent(name)
            guard manager.fileExists(atPath: source.path(percentEncoded: false)) else { continue }
            if (try? manager.moveItem(at: source, to: folder.appendingPathComponent(name))) != nil { any = true }
        }
        if !any { try? manager.removeItem(at: folder) }
        return any
    }

    private static func uniqueName(_ base: String, in folder: URL) -> String {
        let manager = FileManager.default
        var name = base
        var n = 2
        while manager.fileExists(atPath: folder.appendingPathComponent(name).path(percentEncoded: false)) {
            name = "\(base) \(n)"
            n += 1
        }
        return name
    }
}

/// Carries a value the compiler can't prove sendable across a task boundary.
/// Used for backends, which are safe to use from any thread.
struct UncheckedSendable<Value>: @unchecked Sendable {
    let value: Value

    init(_ value: Value) {
        self.value = value
    }
}
