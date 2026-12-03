// SPDX-License-Identifier: GPL-3.0-or-later

// The core's encryption API (M8), adapted to EncryptionTypes.swift. Compiled
// only when the core framework is linked; otherwise StubEncryption.swift
// stands in.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

extension EncryptionInfo {
    init(_ status: EncryptionStatus) {
        self.init(
            isSetUp: status.setUp,
            isUnlocked: status.unlocked,
            hasRecoveryCode: status.hasRecoveryCode,
            autoLockMinutes: Int(status.autoLockMinutes),
            encryptedNotes: status.encryptedNotes,
            encryptedFolders: status.encryptedFolders,
            encryptedNotebooks: status.encryptedNotebooks,
            lockedNotebooks: status.lockedNotebooks,
            showLockedTitles: status.showLockedTitles
        )
    }
}

extension CoreLibraryBackend {
    var encryptionLibraryID: String { library.id() }

    func encryptionKey() throws -> String {
        try library.encryptionKey()
    }

    func unlockEncryption(key: String) throws {
        try library.unlockEncryptionWithKey(key: key)
    }

    func encryptionInfo() -> EncryptionInfo {
        (try? library.encryptionStatus()).map(EncryptionInfo.init) ?? .off
    }

    func checkedEncryptionInfo() throws -> EncryptionInfo {
        try EncryptionInfo(library.encryptionStatus())
    }

    func passwordStrength(_ password: String) -> Int {
        Int(InksteadCore.passwordStrength(password: password))
    }

    func setUpEncryption(password: String, recoveryCode: Bool) throws -> String? {
        try library.setUpEncryption(password: password, recoveryCode: recoveryCode)
    }

    func unlockEncryption(password: String) throws {
        try library.unlockEncryption(password: password)
    }

    func recoverEncryption(code: String, newPassword: String) throws {
        try library.recoverEncryption(code: code, newPassword: newPassword)
    }

    func changeEncryptionPassword(old: String, new: String) throws {
        try library.changeEncryptionPassword(oldPassword: old, newPassword: new)
    }

    func newEncryptionRecoveryCode() throws -> String {
        try library.newEncryptionRecoveryCode()
    }

    func removeEncryptionRecoveryCode() throws {
        try library.removeEncryptionRecoveryCode()
    }

    func setEncryptionAutoLock(minutes: Int) throws {
        try library.setEncryptionAutoLock(minutes: UInt32(max(minutes, 0)))
    }

    func lockEncryption() throws {
        try library.lockEncryption()
    }

    func lockEncryptionIfIdle(inBackground: Bool) throws -> Bool {
        try library.lockEncryptionIfIdle(inBackground: inBackground)
    }

    func encrypt(_ path: String) throws -> LibraryEntry {
        try LibraryEntry(library.encryptItem(path: path))
    }

    func decrypt(_ path: String) throws -> LibraryEntry {
        try LibraryEntry(library.decryptItem(path: path))
    }
}
#endif
