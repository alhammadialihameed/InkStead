// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Encryption as the stub core fakes it: nothing is encrypted for real. The
// password is kept in memory, notes and folders are only marked, and a note
// marked encrypted refuses to open while locked, like the core's.

/// The stub's encryption, shared by the one stub library.
final class StubEncryptionState: @unchecked Sendable {
    static let shared = StubEncryptionState()

    private let lock = NSLock()
    private(set) var password: String?
    private(set) var recoveryCode: String?
    private(set) var unlocked = false
    private(set) var autoLock = 5
    private(set) var paths: Set<String> = []
    private(set) var folders: Set<String> = []
    /// M9: locked notebooks by path, and those opened since the last lock.
    private(set) var lockedBooks: Set<String> = []
    private(set) var grants: Set<String> = []
    private(set) var showLockedTitles = false
    /// For tests: reading the setting fails, as an unreadable one would.
    var statusFails = false

    func with<T>(_ body: (StubEncryptionState) throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body(self)
    }

    func isEncrypted(_ path: String) -> Bool {
        with { $0.paths.contains(path) || $0.folders.contains(path) }
    }

    func isLockedNotebook(_ path: String) -> Bool {
        with { $0.lockedBooks.contains(path) }
    }

    /// A locked notebook that may not open now.
    func isClosedNotebook(_ path: String) -> Bool {
        with { $0.lockedBooks.contains(path) && (!$0.unlocked || !$0.grants.contains(path)) }
    }

    /// A closed locked notebook while titles of locked notebooks are hidden.
    func hidesTitle(_ path: String) -> Bool {
        with { !$0.showLockedTitles && $0.lockedBooks.contains(path) && (!$0.unlocked || !$0.grants.contains(path)) }
    }

    func isLockedNote(_ path: String) -> Bool {
        with { !$0.unlocked && $0.paths.contains(path) }
    }

    fileprivate func setUp(password: String, code: String?) {
        self.password = password
        recoveryCode = code
        unlocked = true
    }

    fileprivate func set(unlocked: Bool) {
        self.unlocked = unlocked
        if !unlocked { grants = [] }
    }
    fileprivate func setLocked(_ path: String, _ on: Bool) {
        if on { lockedBooks.insert(path) } else { lockedBooks.remove(path) }
    }
    fileprivate func grant(_ path: String) { grants.insert(path) }
    fileprivate func revokeAll() { grants = [] }
    fileprivate func set(showLockedTitles: Bool) { self.showLockedTitles = showLockedTitles }
    fileprivate func set(password: String) { self.password = password }
    fileprivate func set(recoveryCode: String?) { self.recoveryCode = recoveryCode }
    fileprivate func set(autoLock: Int) { self.autoLock = autoLock }
    fileprivate func mark(_ path: String, folder: Bool, on: Bool) {
        if folder {
            if on { folders.insert(path) } else { folders.remove(path) }
        } else {
            if on { paths.insert(path) } else { paths.remove(path) }
        }
    }

    /// Back to no password, for tests.
    func reset() {
        with { state in
            state.password = nil
            state.recoveryCode = nil
            state.unlocked = false
            state.autoLock = 5
            state.paths = []
            state.folders = []
            state.lockedBooks = []
            state.showLockedTitles = false
            state.grants = []
            state.statusFails = false
        }
    }
}

extension StubLibraryBackend {
    private var state: StubEncryptionState { .shared }

    var encryptionLibraryID: String { "stub" }

    func encryptionKey() throws -> String {
        try state.with { s in
            guard s.unlocked, let password = s.password else { throw StubEncryptionError.locked }
            return "AGE-SECRET-KEY-STUB-" + password
        }
    }

    func unlockEncryption(key: String) throws {
        try state.with { s in
            guard let password = s.password, key == "AGE-SECRET-KEY-STUB-" + password else {
                throw StubEncryptionError.wrongPassword
            }
            s.set(unlocked: true)
        }
        events.post(LibraryEvent(kind: .settings, path: "encryption"))
    }

    func checkedEncryptionInfo() throws -> EncryptionInfo {
        if state.with({ $0.statusFails }) { throw StubEncryptionError.unreadable }
        return encryptionInfo()
    }

    func encryptionInfo() -> EncryptionInfo {
        state.with { s in
            EncryptionInfo(
                isSetUp: s.password != nil, isUnlocked: s.unlocked, hasRecoveryCode: s.recoveryCode != nil,
                autoLockMinutes: s.autoLock, encryptedNotes: s.paths.sorted(), encryptedFolders: s.folders.sorted(),
                lockedNotebooks: s.lockedBooks.sorted(), showLockedTitles: s.showLockedTitles
            )
        }
    }

    /// A rough stand-in for zxcvbn: length and kinds of characters.
    func passwordStrength(_ password: String) -> Int {
        if password.isEmpty { return 0 }
        let kinds = [
            password.contains(where: \.isLowercase), password.contains(where: \.isUppercase),
            password.contains(where: \.isNumber), password.contains(where: { !$0.isLetter && !$0.isNumber }),
        ].filter { $0 }.count
        switch password.count {
        case ..<6: return 0
        case ..<9: return min(1 + kinds / 3, 2)
        case ..<13: return min(1 + kinds / 2, 3)
        case ..<20: return min(2 + kinds / 2, 4)
        default: return 4
        }
    }

    private func requireStrong(_ password: String) throws {
        if passwordStrength(password) < PasswordStrength.minimum.rawValue { throw StubEncryptionError.weakPassword }
    }

    func setUpEncryption(password: String, recoveryCode: Bool) throws -> String? {
        try requireStrong(password)
        let code = recoveryCode ? "K7QM-3XWD-9HNP-T2VR-6CJF-Y8BE" : nil
        state.with { $0.setUp(password: password, code: code) }
        events.post(LibraryEvent(kind: .settings, path: "encryption"))
        return code
    }

    func unlockEncryption(password: String) throws {
        try state.with { s in
            guard s.password == password else { throw StubEncryptionError.wrongPassword }
            s.set(unlocked: true)
        }
        events.post(LibraryEvent(kind: .settings, path: "encryption"))
    }

    func recoverEncryption(code: String, newPassword: String) throws {
        try requireStrong(newPassword)
        try state.with { s in
            let typed = code.uppercased().filter { $0.isLetter || $0.isNumber }
            guard let real = s.recoveryCode, typed == real.filter({ $0 != "-" }) else {
                throw StubEncryptionError.wrongPassword
            }
            s.set(password: newPassword)
            s.set(unlocked: true)
        }
        events.post(LibraryEvent(kind: .settings, path: "encryption"))
    }

    func changeEncryptionPassword(old: String, new: String) throws {
        try state.with { s in
            guard s.password == old else { throw StubEncryptionError.wrongPassword }
        }
        try requireStrong(new)
        state.with { $0.set(password: new) }
    }

    func newEncryptionRecoveryCode() throws -> String {
        try state.with { s in
            guard s.unlocked else { throw StubEncryptionError.locked }
            let code = "R4ND-0M7C-0DE8-HN2P-QW3X-ZT5V"
            s.set(recoveryCode: code)
            return code
        }
    }

    func removeEncryptionRecoveryCode() throws {
        state.with { $0.set(recoveryCode: nil) }
    }

    func setEncryptionAutoLock(minutes: Int) throws {
        state.with { $0.set(autoLock: minutes) }
    }

    func lockEncryption() throws {
        state.with { $0.set(unlocked: false) }
        events.post(LibraryEvent(kind: .settings, path: "encryption"))
    }

    func lockEncryptionIfIdle(inBackground: Bool) throws -> Bool {
        let due = state.with { $0.unlocked && $0.autoLock == 0 && inBackground }
        if due { try lockEncryption() }
        return due
    }

    func encrypt(_ path: String) throws -> LibraryEntry {
        let entry = try item(path)
        try state.with { s in
            guard s.unlocked else { throw StubEncryptionError.locked }
            if entry.kind == .folder {
                s.mark(path, folder: true, on: true)
            }
        }
        if entry.kind == .folder {
            for child in try listFolder(path, sort: SortSpec()) where child.kind == .note {
                state.with { $0.mark(child.path, folder: false, on: true) }
            }
        } else {
            state.with { $0.mark(path, folder: false, on: true) }
        }
        events.post(LibraryEvent(kind: .tree, path: nil))
        return try item(path)
    }

    func decrypt(_ path: String) throws -> LibraryEntry {
        try state.with { s in
            guard s.unlocked else { throw StubEncryptionError.locked }
            if s.lockedBooks.contains(path) {
                guard s.grants.contains(path) else { throw StubEncryptionError.locked }
                s.setLocked(path, false)
            }
            s.mark(path, folder: true, on: false)
            s.mark(path, folder: false, on: false)
            for p in s.paths where p.hasPrefix(path + "/") { s.mark(p, folder: false, on: false) }
        }
        events.post(LibraryEvent(kind: .tree, path: nil))
        return try item(path)
    }
}

// MARK: Locked notebooks (M9)

extension StubLibraryBackend {
    private var lockState: StubEncryptionState { .shared }

    func notebookAccess(_ path: String) -> NotebookAccessKind {
        lockState.with { s in
            guard s.paths.contains(path) else { return .open }
            if !s.unlocked { return .unlock }
            return s.lockedBooks.contains(path) && !s.grants.contains(path) ? .authenticate : .open
        }
    }

    func grantNotebook(_ path: String) throws {
        try lockState.with { s in
            guard s.lockedBooks.contains(path) else { return }
            guard s.unlocked else { throw StubEncryptionError.locked }
            s.grant(path)
        }
    }

    func lockNotebook(_ path: String) throws -> LibraryEntry {
        let entry = try item(path)
        guard entry.kind == .notebook else { throw StubError.notFound(path) }
        try lockState.with { s in
            guard s.password != nil, s.unlocked else { throw StubEncryptionError.locked }
            s.mark(path, folder: false, on: true)
            s.setLocked(path, true)
            s.grant(path)
        }
        events.post(LibraryEvent(kind: .tree, path: nil))
        events.post(LibraryEvent(kind: .settings, path: "encryption"))
        return try item(path)
    }

    func removeNotebookLock(_ path: String) throws -> LibraryEntry {
        guard lockState.isLockedNotebook(path) else { return try item(path) }
        return try decrypt(path)
    }

    func lockNotebooks() throws {
        lockState.with { $0.revokeAll() }
        events.post(LibraryEvent(kind: .tree, path: nil))
        events.post(LibraryEvent(kind: .settings, path: "encryption"))
    }

    func setShowLockedTitles(_ show: Bool) throws {
        lockState.with { $0.set(showLockedTitles: show) }
        events.post(LibraryEvent(kind: .tree, path: nil))
        events.post(LibraryEvent(kind: .settings, path: "encryption"))
    }
}
