// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Security

// App-side types for backups to WebDAV and Nextcloud (SYN-19) and restoring
// them (SYN-22). They mirror the UniFFI records BackupSettings, BackupEntry
// and BackupSchedule under their own names; only CoreAdapter+Backup.swift
// converts.

/// How often the app backs up by itself.
enum BackupFrequency: String, CaseIterable, Identifiable {
    case off, daily, weekly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: L10n.tr("Off")
        case .daily: L10n.tr("Every day")
        case .weekly: L10n.tr("Every week")
        }
    }
}

/// The library's backup server and the last result.
struct BackupConfig: Equatable {
    /// The WebDAV folder that answered; empty when no server is set up.
    var url = ""
    var user = ""
    var frequency = BackupFrequency.daily
    var lastBackup: Date?
    /// Why the last attempt failed; empty after a success.
    var lastError = ""
    /// Backups are encrypted with the password for encrypted notes.
    var encrypt = false

    var isSetUp: Bool { !url.isEmpty }

    /// "cloud.example.org · ali".
    var summary: String {
        let host = URL(string: url)?.host() ?? url
        return user.isEmpty ? host : "\(host) · \(user)"
    }
}

/// One backup on the server.
struct BackupItem: Identifiable, Hashable {
    /// The file name, "Inkstead-<library>-<time>.zip", or ".zip.age" when
    /// encrypted.
    var name: String
    var library: String
    var size: Int64
    var created: Date
    /// Restoring it needs the password for encrypted notes or the recovery code.
    var encrypted = false

    var id: String { name }
}

/// Backups of the open library. The calls marked as waiting for the network
/// are made off the main thread; the password comes from the Keychain.
protocol BackupBackend: AnyObject {
    func backupConfig() -> BackupConfig
    /// Checks the sign-in and keeps the address and user name. Waits for the network.
    func connectBackup(url: String, user: String, password: String) throws -> BackupConfig
    /// Forgets the server; the backups on it stay.
    func disconnectBackup() throws
    func setBackupFrequency(_ frequency: BackupFrequency) throws
    /// "Encrypt backup". On needs the password for encrypted notes to be set up.
    func setBackupEncryption(_ on: Bool) throws
    /// A scheduled backup should run now.
    func isBackupDue() -> Bool
    /// Waits for the network.
    func backUpNow(password: String) throws -> BackupItem
    /// Newest first. Waits for the network.
    func listBackups(password: String) throws -> [BackupItem]
}

/// The app password of a backup server, in the Keychain: this device only,
/// readable while the device is unlocked, never synced and never written by
/// the core. One entry per server and user, so a restored library finds it.
enum BackupPassword {
    private static let service = "org.inkstead.app.webdav"

    private static func query(_ config: BackupConfig) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "\(config.user)@\(config.url)",
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
        ]
    }

    static func password(for config: BackupConfig) -> String? {
        guard config.isSetUp else { return nil }
        var q = query(config)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Replaces the password; nil or empty removes it.
    @discardableResult
    static func set(_ password: String?, for config: BackupConfig) -> Bool {
        SecItemDelete(query(config) as CFDictionary)
        guard let password, !password.isEmpty, let data = password.data(using: .utf8) else { return true }
        var q = query(config)
        q[kSecValueData as String] = data
        // After first unlock, so a backup in the background can read it.
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
}
