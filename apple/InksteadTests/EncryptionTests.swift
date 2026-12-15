// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead
#if canImport(InksteadCore)
import InksteadCore
#endif

/// Per-file encryption (M8, SYN-23): the strength labels, which menu entry
/// an item gets, the error texts, the stub's flow and, with the core
/// linked, a round trip through the real core.
final class EncryptionTests: XCTestCase {
    override func setUp() {
        super.setUp()
        StubEncryptionState.shared.reset()
    }

    override func tearDown() {
        StubEncryptionState.shared.reset()
        super.tearDown()
    }

    private func entry(_ path: String, _ kind: EntryKind, encrypted: Bool = false) -> LibraryEntry {
        LibraryEntry(
            path: path, name: LibraryPath.stem(path), kind: kind, parent: LibraryPath.parent(path),
            modifiedMs: 0, createdMs: 0, size: 0, childCount: 0, notebookID: nil, encrypted: encrypted
        )
    }

    func testStrengthNeedsFair() {
        XCTAssertEqual(PasswordStrength(score: -3), .veryWeak)
        XCTAssertEqual(PasswordStrength(score: 9), .strong)
        XCTAssertFalse(PasswordStrength.weak.isEnough)
        XCTAssertTrue(PasswordStrength.fair.isEnough)
        XCTAssertTrue(NewPasswordFields.isReady("a b c d", "a b c d", .good))
        XCTAssertFalse(NewPasswordFields.isReady("a b c d", "a b c e", .good))
        XCTAssertFalse(NewPasswordFields.isReady("abc", "abc", .weak))
    }

    func testMenuOffersEncryptionForNotesNotebooksAndFolders() {
        XCTAssertEqual(EncryptionMenu.entry(for: entry("A/Diary.md", .note)), .encrypt)
        XCTAssertEqual(EncryptionMenu.entry(for: entry("A/Diary.md.age", .note, encrypted: true)), .decrypt)
        XCTAssertEqual(EncryptionMenu.entry(for: entry("A", .folder)), .encrypt)
        XCTAssertEqual(EncryptionMenu.entry(for: entry("A", .folder, encrypted: true)), .decrypt)
        XCTAssertEqual(EncryptionMenu.entry(for: entry("", .folder)), .none)
        XCTAssertEqual(EncryptionMenu.entry(for: entry("Book.ink", .notebook)), .encrypt)
        XCTAssertEqual(EncryptionMenu.entry(for: entry("Book.ink", .notebook, encrypted: true)), .decrypt)
        XCTAssertEqual(EncryptionMenu.entry(for: entry("todo.txt", .note)), .none)
        XCTAssertEqual(EncryptionMenu.entry(for: entry("Paper.pdf", .file)), .none)
    }

    func testEncryptedNoteNameHasNoExtension() {
        XCTAssertEqual(LibraryPath.stem("Courses/Diary.md.age"), "Diary")
        XCTAssertEqual(LibraryPath.stem("Courses/Diary.md"), "Diary")
    }

    func testAutoLockChoicesAreTheCoresOnes() {
        XCTAssertEqual(AutoLock.allCases.map(\.rawValue), [0, 1, 5, 15, 60])
    }

    func testStubLocksAndUnlocks() throws {
        let library = StubLibraryBackend()
        let note = try library.createNote(in: "", title: "Diary")
        XCTAssertThrowsError(try library.setUpEncryption(password: "abc", recoveryCode: false)) {
            XCTAssertEqual(EncryptionFailure($0), .weakPassword)
        }
        let code = try library.setUpEncryption(password: "correct horse battery", recoveryCode: true)
        XCTAssertNotNil(code)
        XCTAssertTrue(try library.encrypt(note.path).encrypted)
        try library.lockEncryption()
        XCTAssertFalse(library.encryptionInfo().isUnlocked)
        XCTAssertThrowsError(try library.openNote(note.path)) {
            XCTAssertEqual(EncryptionFailure($0), .locked)
        }
        XCTAssertThrowsError(try library.unlockEncryption(password: "nope")) {
            XCTAssertEqual(EncryptionFailure($0), .wrongPassword)
        }
        try library.recoverEncryption(code: code!.lowercased(), newPassword: "another long password 7")
        XCTAssertTrue(library.encryptionInfo().isUnlocked)
        _ = try library.openNote(note.path)
        XCTAssertFalse(try library.decrypt(note.path).encrypted)
    }

    func testStubHandsOutTheKeyOnlyWhileUnlocked() throws {
        let library = StubLibraryBackend()
        _ = try library.setUpEncryption(password: "correct horse battery", recoveryCode: false)
        let key = try library.encryptionKey()
        try library.lockEncryption()
        XCTAssertThrowsError(try library.encryptionKey()) {
            XCTAssertEqual(EncryptionFailure($0), .locked)
        }
        try library.unlockEncryption(key: key)
        XCTAssertTrue(library.encryptionInfo().isUnlocked)
    }

    func testFailureTexts() {
        XCTAssertEqual(EncryptionFailure.wrongPassword.message, EL.tr("Wrong password. Try again."))
        XCTAssertEqual(EncryptionInfo(isSetUp: true, isUnlocked: false).summary, EL.tr("Locked"))
        XCTAssertEqual(EncryptionInfo.off.summary, EL.tr("Not set up"))
    }

    #if canImport(InksteadCore)
    @MainActor
    func testCoreEncryptsAndRefusesWhileLocked() throws {
        // scrypt runs at the real work factor: a few seconds each in a debug build.
        let root = FileManager.default.temporaryDirectory.appending(path: "enc-\(UUID().uuidString)")
        let data = FileManager.default.temporaryDirectory.appending(path: "enc-data-\(UUID().uuidString)")
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: data)
        }
        let library = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        let note = try library.createNote(in: "", title: "Diary")
        _ = try library.setUpEncryption(password: "correct horse battery staple", recoveryCode: false)
        let encrypted = try library.encrypt(note.path)
        XCTAssertEqual(encrypted.path, "Diary.md.age")
        XCTAssertEqual(encrypted.name, "Diary")
        XCTAssertTrue(encrypted.encrypted)
        let store = LibraryStore(backend: library)
        store.refreshEncryption()
        let original = try library.openNote(encrypted.path)
        let draft = "Last edit before locking"
        try original.setText(draft)
        // Lock before the editor's debounce timer fires.
        store.lockEncryptionNow()
        XCTAssertFalse(store.encryption.isUnlocked)
        XCTAssertNil(store.errorMessage)
        XCTAssertThrowsError(try library.openNote(encrypted.path)) {
            XCTAssertEqual(EncryptionFailure($0), .locked)
        }
        XCTAssertThrowsError(try library.unlockEncryption(password: "wrong")) {
            XCTAssertEqual(EncryptionFailure($0), .wrongPassword)
        }
        try library.unlockEncryption(password: "correct horse battery staple")
        store.refreshEncryption()
        let fresh = try library.openNote(encrypted.path)
        XCTAssertFalse(original === fresh)
        XCTAssertEqual(fresh.text(), draft)
        try library.setEncryptionAutoLock(minutes: 0)
        let last = "Last edit before backgrounding"
        try fresh.setText(last)
        store.lockEncryptionIfIdle(inBackground: true)
        XCTAssertFalse(store.encryption.isUnlocked)
        XCTAssertNil(store.errorMessage)
        try library.unlockEncryption(password: "correct horse battery staple")
        XCTAssertEqual(try library.openNote(encrypted.path).text(), last)
        // A delayed callback from the first session must not overwrite the latest edit.
        try? original.setText("Obsolete edit from an earlier session")
        XCTAssertThrowsError(try original.save(), "The previous session still accepts a save")
        let reopened = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        try reopened.unlockEncryption(password: "correct horse battery staple")
        XCTAssertEqual(try reopened.openNote(encrypted.path).text(), last)
    }
    #endif
}
