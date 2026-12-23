// SPDX-License-Identifier: GPL-3.0-or-later

// The core's WebDAV backup API (M8), adapted to BackupTypes.swift. Compiled
// only when the core framework is linked; otherwise StubBackup.swift stands in.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

extension BackupFrequency {
    init(_ schedule: BackupSchedule) {
        switch schedule {
        case .off: self = .off
        case .daily: self = .daily
        case .weekly: self = .weekly
        }
    }

    var core: BackupSchedule {
        switch self {
        case .off: .off
        case .daily: .daily
        case .weekly: .weekly
        }
    }
}

extension BackupConfig {
    init(_ settings: BackupSettings) {
        self.init(
            url: settings.url,
            user: settings.user,
            folder: settings.folder,
            folderLabel: settings.folderLabel,
            frequency: BackupFrequency(settings.schedule),
            lastBackup: settings.lastBackupMs > 0 ? Date(timeIntervalSince1970: Double(settings.lastBackupMs) / 1000) : nil,
            lastError: settings.lastError,
            encrypt: settings.encrypt
        )
    }
}

extension BackupItem {
    init(_ entry: BackupEntry) {
        self.init(
            name: entry.name,
            library: entry.library,
            size: Int64(clamping: entry.size),
            created: Date(timeIntervalSince1970: Double(entry.createdMs) / 1000),
            encrypted: entry.encrypted
        )
    }
}

extension CoreLibraryBackend {
    func backupConfig() -> BackupConfig {
        BackupConfig(library.backupSettings())
    }

    func connectBackup(url: String, user: String, password: String) throws -> BackupConfig {
        try BackupConfig(library.connectWebdav(url: url, user: user, password: password))
    }

    func chooseBackupFolder(path: String, label: String) throws -> BackupConfig {
        try BackupConfig(library.setBackupFolder(folder: path, label: label, direct: true))
    }

    func disconnectBackup() throws {
        try library.disconnectWebdav()
    }

    func setBackupFrequency(_ frequency: BackupFrequency) throws {
        try library.setBackupSchedule(schedule: frequency.core)
    }

    func setBackupEncryption(_ on: Bool) throws {
        try library.setBackupEncryption(on: on)
    }

    func isBackupDue() -> Bool {
        library.backupDue()
    }

    func backUpNow(password: String) throws -> BackupItem {
        try BackupItem(library.backUpNow(password: password))
    }

    func listBackups(password: String) throws -> [BackupItem] {
        try library.listBackups(password: password).map(BackupItem.init)
    }
}

extension CoreSync {
    /// Unpacks a backup into the empty folder `targetDir` as a new library;
    /// an encrypted one needs `backupPassword`. Waits for the network.
    static func restoreBackup(url: String, user: String, password: String, name: String, backupPassword: String?, targetDir: String) throws {
        if let backupPassword {
            _ = try InksteadCore.restoreWebdavBackupWithPassword(
                url: url, user: user, password: password, name: name, backupPassword: backupPassword, targetDir: targetDir)
        } else {
            _ = try InksteadCore.restoreWebdavBackup(url: url, user: user, password: password, name: name, targetDir: targetDir)
        }
    }

    /// A backup from a folder on this device, like `restoreBackup`.
    static func restoreFolderBackup(folder: String, name: String, backupPassword: String?, targetDir: String) throws {
        _ = try InksteadCore.restoreFolderBackup(folder: folder, name: name, backupPassword: backupPassword ?? "", targetDir: targetDir)
    }

    static func checkFolderBackupPassword(folder: String, name: String, backupPassword: String) throws {
        try InksteadCore.checkFolderBackupPassword(folder: folder, name: name, backupPassword: backupPassword)
    }

    static let serverFiles = ServerFiles(
        check: { try InksteadCore.webdavCheck(url: $0.url, user: $0.user, password: $0.password) },
        folder: { account, path in
            try InksteadCore.webdavFolder(url: account.url, user: account.user, password: account.password, path: path)
                .map { ServerItem(name: $0.name, isFolder: $0.isFolder) }
        },
        find: { account, path, extensions in
            try InksteadCore.findWebdavFiles(url: account.url, user: account.user, password: account.password, path: path,
                                             extensions: extensions).map(\.path)
        },
        fetch: { account, path, file, target in
            try InksteadCore.downloadWebdavFile(url: account.url, user: account.user, password: account.password, folder: path,
                                                path: file, targetDir: target.path(percentEncoded: false))
        }
    )

    /// Nextcloud Login Flow v2: the page to open and what to poll. Waits for the network.
    static func nextcloudLoginStart(server: String) throws -> NextcloudSignInStep {
        let login = try InksteadCore.nextcloudLoginStart(server: server)
        guard let url = URL(string: login.loginUrl) else { throw CloudSignInError.badURL }
        return NextcloudSignInStep(loginURL: url, endpoint: login.pollEndpoint, token: login.pollToken)
    }

    /// Nil while the person is still signing in. Waits for the network.
    static func nextcloudLoginPoll(_ step: NextcloudSignInStep) throws -> WebDavCredentials? {
        try InksteadCore.nextcloudLoginPoll(pollEndpoint: step.endpoint, pollToken: step.token).map {
            WebDavCredentials(url: $0.webdavUrl, user: $0.loginName, password: $0.appPassword)
        }
    }

    /// Checks an encrypted backup's password or recovery code without
    /// downloading the backup. Waits for the network.
    static func checkBackupPassword(url: String, user: String, password: String, name: String, backupPassword: String) throws {
        try InksteadCore.checkWebdavBackupPassword(url: url, user: user, password: password, name: name, backupPassword: backupPassword)
    }
}
#endif
