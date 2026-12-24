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
        if config.isFolder {
            try BackupFolder.withAccess(config) {
                try CoreSync.restoreFolderBackup(folder: config.folder, name: name, backupPassword: backupPassword, targetDir: path)
            }
        } else {
            try CoreSync.restoreBackup(url: config.url, user: config.user, password: password, name: name,
                                       backupPassword: backupPassword, targetDir: path)
        }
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
        if config.isFolder {
            try BackupFolder.withAccess(config) {
                try CoreSync.checkFolderBackupPassword(folder: config.folder, name: name, backupPassword: backupPassword)
            }
            return
        }
        try CoreSync.checkBackupPassword(url: config.url, user: config.user, password: password, name: name,
                                         backupPassword: backupPassword)
        #else
        _ = try StubLibraryBackend.shared.listBackups(password: password)
        try StubLibraryBackend.shared.checkBackupPassword(name: name, backupPassword: backupPassword)
        #endif
    }

    /// Reading another app's backup from a WebDAV server; nil without the
    /// core, so the import sheet does not offer it.
    static var serverFiles: ServerFiles? {
        #if canImport(InksteadCore)
        return CoreSync.serverFiles
        #else
        return nil
        #endif
    }

    /// Starts Nextcloud Login Flow v2 on `server`. The stub answers with a
    /// page whose poll succeeds on the second try. Waits for the network.
    static func nextcloudLoginStart(server: String) throws -> NextcloudSignInStep {
        #if canImport(InksteadCore)
        return try CoreSync.nextcloudLoginStart(server: server)
        #else
        guard NextcloudSignIn.canStart(server) else { throw StubError.invalid(L10n.tr("The server could not be reached.")) }
        var host = server.trimmingCharacters(in: .whitespaces)
        if let r = host.range(of: "://") { host = String(host[r.upperBound...]) }
        host = host.split(separator: "/").first.map(String.init) ?? host
        StubNextcloud.reset()
        return NextcloudSignInStep(loginURL: URL(string: "https://\(host)/index.php/login/v2/flow/stub")!,
                                   endpoint: "https://\(host)/index.php/login/v2/poll", token: "stub-token")
        #endif
    }

    /// Nil while the person is still signing in. Waits for the network.
    static func nextcloudLoginPoll(_ step: NextcloudSignInStep) throws -> WebDavCredentials? {
        #if canImport(InksteadCore)
        return try CoreSync.nextcloudLoginPoll(step)
        #else
        let n = StubNextcloud.nextPoll()
        guard n >= 2 else { return nil }
        let server = step.endpoint.replacingOccurrences(of: "index.php/login/v2/poll", with: "")
        return WebDavCredentials(url: server + "remote.php/dav/files/ali/", user: "ali", password: "stub-app-password")
        #endif
    }

    /// The Nextcloud sign-in for Settings, with the browser and the core (or stub).
    @MainActor
    static func nextcloudSignIn(open: @escaping @MainActor (URL) async -> Bool) -> NextcloudSignIn {
        NextcloudSignIn(
            begin: { server in
                try await Task.detached(priority: .userInitiated) { try nextcloudLoginStart(server: server) }.value
            },
            poll: { step in
                try await Task.detached(priority: .utility) { try nextcloudLoginPoll(step) }.value
            },
            open: open
        )
    }

    /// Joins the library that syncs through this WebDAV folder (SYN-19) into
    /// the empty folder `path`; then `finish` waits for the other device's
    /// answer. Waits for the network: call it off the main thread.
    static func startJoinFromWebDav(_ credentials: WebDavCredentials, path: String, deviceName: String) throws -> PendingJoin {
        #if canImport(InksteadCore)
        let pending = try CoreSync.startJoinFromWebDav(
            credentials, targetDir: path, appDataDir: SyncIdentity.appDataURL.path(percentEncoded: false),
            deviceName: deviceName, platform: SyncIdentity.platform
        )
        return RegisteringJoin(pending, path: path)
        #else
        let stub = StubLibraryBackend.shared
        if credentials.password.isEmpty || credentials.password == "wrong" {
            throw StubError.invalid(L10n.tr("The server refused the user name or app password."))
        }
        return StubPendingJoin(delay: 3) {
            _ = try stub.enableWebDavSync(credentials)
            return stub
        }
        #endif
    }
}

#if !canImport(InksteadCore)
/// The stub's Nextcloud: the second poll grants access.
enum StubNextcloud {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var polls = 0

    static func reset() {
        lock.lock()
        polls = 0
        lock.unlock()
    }

    static func nextPoll() -> Int {
        lock.lock()
        defer { lock.unlock() }
        polls += 1
        return polls
    }
}
#endif
