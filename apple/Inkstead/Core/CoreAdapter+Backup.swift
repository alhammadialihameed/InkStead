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
            frequency: BackupFrequency(settings.schedule),
            lastBackup: settings.lastBackupMs > 0 ? Date(timeIntervalSince1970: Double(settings.lastBackupMs) / 1000) : nil,
            lastError: settings.lastError
        )
    }
}

extension BackupItem {
    init(_ entry: BackupEntry) {
        self.init(
            name: entry.name,
            library: entry.library,
            size: Int64(clamping: entry.size),
            created: Date(timeIntervalSince1970: Double(entry.createdMs) / 1000)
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

    func disconnectBackup() throws {
        try library.disconnectWebdav()
    }

    func setBackupFrequency(_ frequency: BackupFrequency) throws {
        try library.setBackupSchedule(schedule: frequency.core)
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
    /// Unpacks a backup into the empty folder `targetDir` as a new library.
    /// Waits for the network.
    static func restoreBackup(url: String, user: String, password: String, name: String, targetDir: String) throws {
        _ = try InksteadCore.restoreWebdavBackup(url: url, user: user, password: password, name: name, targetDir: targetDir)
    }
}
#endif
