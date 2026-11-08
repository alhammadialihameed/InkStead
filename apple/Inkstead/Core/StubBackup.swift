// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Backups as the stub core fakes them: any address and user work with any
// password except "wrong", and each backup adds an entry to a list that
// starts with two older ones. Nothing leaves the device. With "Encrypt
// backup" on, entries are marked encrypted and restoring one needs the
// stub's password for encrypted notes or its recovery code.

/// The stub's backup server, shared by the one stub library.
final class StubBackupState: @unchecked Sendable {
    static let shared = StubBackupState()

    private let lock = NSLock()
    private var config = BackupConfig()
    private var items: [BackupItem] = []

    func with<T>(_ body: (inout BackupConfig, inout [BackupItem]) throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body(&config, &items)
    }

    /// Back to no server, for tests.
    func reset() {
        with { config, items in
            config = BackupConfig()
            items = []
        }
    }
}

extension StubLibraryBackend {
    private func checkPassword(_ password: String) throws {
        if password.isEmpty || password == "wrong" {
            throw StubError.invalid(L10n.tr("The server refused the user name or app password."))
        }
    }

    func backupConfig() -> BackupConfig {
        StubBackupState.shared.with { config, _ in config }
    }

    func connectBackup(url: String, user: String, password: String) throws -> BackupConfig {
        try checkPassword(password)
        var address = url.trimmingCharacters(in: .whitespaces)
        if !address.contains("://") { address = "https://" + address }
        guard let parsed = URL(string: address), parsed.host() != nil else {
            throw StubError.invalid("the server address is not a URL")
        }
        if !address.hasSuffix("/") { address += "/" }
        let name = user.trimmingCharacters(in: .whitespaces)
        return StubBackupState.shared.with { config, items in
            if config.url != address || config.user != name {
                config.lastBackup = nil
                config.lastError = ""
            }
            config.url = address
            config.user = name
            if items.isEmpty {
                let day: TimeInterval = 24 * 3600
                items = [
                    BackupItem(name: "Inkstead-My notes-earlier-2.zip", library: "My notes", size: 41_200_000, created: Date().addingTimeInterval(-8 * day)),
                    BackupItem(name: "Inkstead-My notes-earlier-1.zip", library: "My notes", size: 40_900_000, created: Date().addingTimeInterval(-1 * day)),
                ]
            }
            return config
        }
    }

    /// A path with "readonly" in it is refused, so the error can be tried out.
    func chooseBackupFolder(path: String, label: String) throws -> BackupConfig {
        let folder = path.trimmingCharacters(in: .whitespaces)
        guard !folder.isEmpty else { throw StubError.invalid("no backup folder is chosen") }
        if folder.contains("readonly") {
            throw StubError.invalid(L10n.tr("Inkstead can't write to this folder. Choose another one."))
        }
        return StubBackupState.shared.with { config, items in
            if config.folder != folder || !config.url.isEmpty {
                config.lastBackup = nil
                config.lastError = ""
            }
            config.url = ""
            config.user = ""
            config.folder = folder
            config.folderLabel = label
            return config
        }
    }

    func disconnectBackup() throws {
        StubBackupState.shared.with { config, _ in config = BackupConfig() }
    }

    func setBackupFrequency(_ frequency: BackupFrequency) throws {
        StubBackupState.shared.with { config, _ in config.frequency = frequency }
    }

    func setBackupEncryption(_ on: Bool) throws {
        if on && StubEncryptionState.shared.with({ $0.password == nil }) {
            throw StubError.invalid("choose a password for encrypted notes first")
        }
        StubBackupState.shared.with { config, _ in config.encrypt = on }
    }

    /// Like the core: a backup that isn't encrypted always passes.
    func checkBackupPassword(name: String, backupPassword: String?) throws {
        guard name.hasSuffix(".zip.age") else { return }
        guard let backupPassword else { throw StubEncryptionError.locked }
        let fits = StubEncryptionState.shared.with { state in
            backupPassword == state.password
                || (state.recoveryCode.map { Self.looseCode($0) == Self.looseCode(backupPassword) } ?? false)
        }
        if !fits { throw StubEncryptionError.wrongPassword }
    }

    private static func looseCode(_ code: String) -> String {
        code.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    func isBackupDue() -> Bool {
        StubBackupState.shared.with { config, _ in
            guard config.isSetUp else { return false }
            let every: TimeInterval
            switch config.frequency {
            case .off: return false
            case .daily: every = 23 * 3600
            case .weekly: every = 7 * 24 * 3600 - 3600
            }
            return config.lastBackup.map { Date().timeIntervalSince($0) >= every } ?? true
        }
    }

    func backUpNow(password: String) throws -> BackupItem {
        do {
            if !backupConfig().isFolder { try checkPassword(password) }
        } catch {
            StubBackupState.shared.with { config, _ in config.lastError = error.userMessage }
            throw error
        }
        return StubBackupState.shared.with { config, items in
            let now = Date()
            let item = BackupItem(name: "Inkstead-My notes-\(Int(now.timeIntervalSince1970)).zip\(config.encrypt ? ".age" : "")",
                                  library: "My notes", size: 42_100_000, created: now, encrypted: config.encrypt)
            items.insert(item, at: 0)
            config.lastBackup = now
            config.lastError = ""
            return item
        }
    }

    func listBackups(password: String) throws -> [BackupItem] {
        if !backupConfig().isFolder { try checkPassword(password) }
        return StubBackupState.shared.with { _, items in items.sorted { $0.created > $1.created } }
    }
}
