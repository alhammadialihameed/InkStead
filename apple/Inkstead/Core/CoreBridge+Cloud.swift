// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

extension CoreBridge {
    /// The sign-in for joining a library through the person's own cloud
    /// (SYN-29) on a device that has no library yet.
    static func cloudSignInForJoin(_ service: CloudService) throws -> CloudSignInRequest {
        guard service.isConfigured else { throw CloudSignInError.notConfigured }
        #if canImport(InksteadCore)
        return try CoreSync.cloudAuthStartForJoin(service, clientID: service.clientID, redirectURI: service.redirectURI)
        #else
        return try StubLibraryBackend.shared.cloudAuthStart(service, clientID: service.clientID, redirectURI: service.redirectURI)
        #endif
    }

    /// Starts joining the library in the person's cloud folder into the empty
    /// folder `path`, after the sign-in redirected to `redirectURL`. Leaves a
    /// join request there that the library's other devices show with the same
    /// code; then `finish` waits for their answer, as for a QR code. Waits for
    /// the network: call it off the main thread.
    static func startJoinFromCloud(_ service: CloudService, redirectURL: String, path: String, deviceName: String) throws -> PendingJoin {
        #if canImport(InksteadCore)
        let pending = try CoreSync.startJoinFromCloud(
            service, clientID: service.clientID, redirectURL: redirectURL, targetDir: path,
            appDataDir: SyncIdentity.appDataURL.path(percentEncoded: false),
            deviceName: deviceName, platform: SyncIdentity.platform
        )
        return RegisteringJoin(pending, path: path)
        #else
        let stub = StubLibraryBackend.shared
        return StubPendingJoin(delay: 3) {
            _ = try stub.cloudAuthFinish(redirectURL: redirectURL)
            return stub
        }
        #endif
    }

    /// Starts joining the library that syncs through a folder provider (the
    /// iCloud container's `Sync` folder) into the empty folder `path`; then
    /// `finish` waits for another device's answer.
    static func startJoinFromFolder(_ service: CloudService, folder: String, path: String, deviceName: String) throws -> PendingJoin {
        #if canImport(InksteadCore)
        let pending = try CoreSync.startJoinFromFolder(
            service, folder: folder, targetDir: path, appDataDir: SyncIdentity.appDataURL.path(percentEncoded: false),
            deviceName: deviceName, platform: SyncIdentity.platform
        )
        return RegisteringJoin(pending, path: path)
        #else
        let stub = StubLibraryBackend.shared
        return StubPendingJoin(delay: 3) {
            _ = try stub.enableFolderSync(service, folder: folder)
            return stub
        }
        #endif
    }

    /// Restores the backup `name` into the empty folder `path` as a new
    /// library (SYN-22) and opens it. Waits for the network: call it off the
    /// main thread.
    static func restoreBackup(_ config: BackupConfig, password: String, name: String, backupPassword: String?, path: String) throws -> LibraryBackend {
        #if canImport(InksteadCore)
        try CoreSync.restoreBackup(url: config.url, user: config.user, password: password, name: name,
                                   backupPassword: backupPassword, targetDir: path)
        return try openLibrary(path: path)
        #else
        let stub = StubLibraryBackend.shared
        _ = try stub.listBackups(password: password)
        try stub.checkBackupPassword(name: name, backupPassword: backupPassword)
        return stub
        #endif
    }

    /// Checks the password (or recovery code) of an encrypted backup before
    /// the library is switched. Waits for the network.
    static func checkBackupPassword(_ config: BackupConfig, password: String, name: String, backupPassword: String) throws {
        #if canImport(InksteadCore)
        try CoreSync.checkBackupPassword(url: config.url, user: config.user, password: password, name: name,
                                         backupPassword: backupPassword)
        #else
        _ = try StubLibraryBackend.shared.listBackups(password: password)
        try StubLibraryBackend.shared.checkBackupPassword(name: name, backupPassword: backupPassword)
        #endif
    }
}
