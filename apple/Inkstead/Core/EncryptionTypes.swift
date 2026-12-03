// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
#if canImport(InksteadCore)
import InksteadCore
#endif

// App-side types for per-file encryption (M8, SYN-23). They mirror the
// UniFFI record EncryptionStatus under their own name; only
// CoreAdapter+Encryption.swift converts.

/// The library's encryption state, for the settings and before opening an
/// encrypted note.
struct EncryptionInfo: Equatable {
    /// A password has been chosen for this library.
    var isSetUp = false
    var isUnlocked = false
    var hasRecoveryCode = false
    /// 1, 5, 15 or 60, or 0 for "when you leave Inkstead".
    var autoLockMinutes = 5
    var encryptedNotes: [String] = []
    var encryptedFolders: [String] = []
    var encryptedNotebooks: [String] = []
    /// M9: the locked notebooks, also in `encryptedNotebooks`.
    var lockedNotebooks: [String] = []
    /// M9: titles of locked notebooks show while they may not open (synced; off by default).
    var showLockedTitles = false

    static let off = EncryptionInfo()
}

/// How long encrypted notes stay unlocked without use.
enum AutoLock: Int, CaseIterable, Identifiable {
    case whenLeaving = 0
    case oneMinute = 1
    case fiveMinutes = 5
    case fifteenMinutes = 15
    case oneHour = 60

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .whenLeaving: EL.tr("When you leave Inkstead")
        case .oneMinute: EL.tr("1 minute")
        case .fiveMinutes: EL.tr("5 minutes")
        case .fifteenMinutes: EL.tr("15 minutes")
        case .oneHour: EL.tr("1 hour")
        }
    }
}

/// A password's strength as zxcvbn rates it (0 to 4).
enum PasswordStrength: Int, CaseIterable {
    case veryWeak, weak, fair, good, strong

    /// The lowest strength a new password may have.
    static let minimum = PasswordStrength.fair

    init(score: Int) {
        self = PasswordStrength(rawValue: min(max(score, 0), 4)) ?? .veryWeak
    }

    var title: String {
        switch self {
        case .veryWeak: EL.tr("Very weak")
        case .weak: EL.tr("Weak")
        case .fair: EL.tr("Fair")
        case .good: EL.tr("Good")
        case .strong: EL.tr("Strong")
        }
    }

    var isEnough: Bool { rawValue >= PasswordStrength.minimum.rawValue }
}

/// What went wrong in an encryption call, for the screens.
enum EncryptionFailure: Equatable {
    case locked, wrongPassword, weakPassword, other(String)

    init(_ error: Error) {
        #if canImport(InksteadCore)
        if let error = error as? InksteadError {
            switch error {
            case .Locked: self = .locked
            case .WrongPassword: self = .wrongPassword
            case .WeakPassword: self = .weakPassword
            default: self = .other(error.userMessage)
            }
            return
        }
        #endif
        if let error = error as? StubEncryptionError {
            switch error {
            case .locked: self = .locked
            case .wrongPassword: self = .wrongPassword
            case .weakPassword: self = .weakPassword
            }
            return
        }
        self = .other(error.userMessage)
    }

    var message: String {
        switch self {
        case .locked: EL.tr("Encrypted notes are locked.")
        case .wrongPassword: EL.tr("Wrong password. Try again.")
        case .weakPassword: EL.tr("Choose a longer password, or a few unrelated words.")
        case .other(let text): text
        }
    }
}

/// Errors of the stub core's encryption, standing in for the core's.
enum StubEncryptionError: Error {
    case locked, wrongPassword, weakPassword
    /// The tests' unreadable encryption setting.
    case unreadable
}

/// Encryption of the open library. The calls marked as slow run scrypt
/// (about a second) or rewrite the log: call them off the main thread.
protocol EncryptionBackend: AnyObject {
    /// The library's id, for keeping its key behind Face ID.
    var encryptionLibraryID: String { get }
    func encryptionInfo() -> EncryptionInfo
    /// The same, but an error when the setting can't be read, so nothing takes "can't read" for "off".
    func checkedEncryptionInfo() throws -> EncryptionInfo
    /// The key to keep behind Face ID; only while unlocked.
    func encryptionKey() throws -> String
    /// Unlocks with a key kept behind Face ID. Slow.
    func unlockEncryption(key: String) throws
    /// 0 (very weak) to 4 (strong).
    func passwordStrength(_ password: String) -> Int
    /// Chooses the password and unlocks; returns the recovery code if one was asked for. Slow.
    func setUpEncryption(password: String, recoveryCode: Bool) throws -> String?
    /// Slow.
    func unlockEncryption(password: String) throws
    /// Unlocks with the recovery code and sets a new password. Slow.
    func recoverEncryption(code: String, newPassword: String) throws
    /// Slow.
    func changeEncryptionPassword(old: String, new: String) throws
    /// Replaces the recovery code; needs the library unlocked. Slow.
    func newEncryptionRecoveryCode() throws -> String
    func removeEncryptionRecoveryCode() throws
    func setEncryptionAutoLock(minutes: Int) throws
    func lockEncryption() throws
    /// True when it locked.
    func lockEncryptionIfIdle(inBackground: Bool) throws -> Bool
    /// Slow.
    func encrypt(_ path: String) throws -> LibraryEntry
    /// Slow.
    func decrypt(_ path: String) throws -> LibraryEntry
}

/// Strings of per-file encryption (M8). They live in
/// Resources/Encryption.xcstrings (en, nl, ar) and follow the in-app
/// language like `L10n`.
enum EL {
    static let table = "Encryption"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}
