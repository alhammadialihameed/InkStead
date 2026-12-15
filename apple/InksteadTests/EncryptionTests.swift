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
    func testFailedSaveStopsRenameAndPendingEditSurvivesRetryAndMove() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let data = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let files = FileManager.default
        defer {
            try? files.removeItem(at: root)
            try? files.removeItem(at: data)
        }
        let library = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        let folder = try library.createFolder(in: "", name: "Folder")
        let entry = try library.createNote(in: folder.path, title: "Original")
        let editor = try MarkdownEditorModel(library: library, path: entry.path)
        editor.userEdited(range: NSRange(location: 0, length: editor.text.utf16.count), replacement: "Draft", newText: "Draft")
        // Make the parent unavailable without touching the note or its log.
        let parent = root.appending(path: folder.path)
        let parked = root.appending(path: "Parked")
        try files.moveItem(at: parent, to: parked)
        try Data().write(to: parent)
        XCTAssertNil(editor.rename(to: "Changed"))
        XCTAssertNotNil(editor.errorMessage)
        XCTAssertEqual(editor.path, entry.path)
        XCTAssertEqual(editor.text, "Draft")
        try files.removeItem(at: parent)
        try files.moveItem(at: parked, to: parent)
        XCTAssertNotNil(editor.rename(to: "Changed"))
        let renamed = editor.path
        let moved = try library.move(renamed, to: "")
        editor.followMove(to: moved.path)
        XCTAssertEqual(editor.path, moved.path)
        let restored = try library.move(moved.path, to: folder.path)
        editor.followMove(to: restored.path)
        XCTAssertEqual(editor.path, renamed)
        XCTAssertEqual(try String(contentsOf: root.appending(path: renamed), encoding: .utf8), "Draft")
    }

    @MainActor
    func testOnlyCurrentEditorCanRenameAndLinkAfterUnlock() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let data = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: data)
        }
        let library = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        let password = "correct horse battery staple"
        let entry = try library.createNote(in: "", title: "Alpha")
        let source = try library.createNote(in: "", title: "Index")
        let other = try library.openNote(source.path)
        try other.setText("See Alpha")
        try other.save()
        let mention = Mention(sourcePath: source.path, sourceTitle: source.name, line: 0, context: "See Alpha")
        _ = try library.setUpEncryption(password: password, recoveryCode: false)
        let path = try library.encrypt(entry.path).path
        let stale = try MarkdownEditorModel(library: library, path: path)
        try library.lockEncryption()
        try library.unlockEncryption(password: password)
        let current = try MarkdownEditorModel(library: library, path: path)
        current.userEdited(range: NSRange(location: 0, length: current.text.utf16.count), replacement: "Latest", newText: "Latest")
        current.saveNow()
        XCTAssertFalse(stale.link(mention))
        XCTAssertNil(stale.targetPath(for: try XCTUnwrap(WikiLink(source: "[[Unwanted]]"))))
        XCTAssertThrowsError(try library.item("Unwanted.md"))
        XCTAssertEqual(other.text(), "See Alpha")
        XCTAssertNil(stale.rename(to: "Obsolete"))
        XCTAssertEqual(try library.item(path).path, path)
        XCTAssertEqual(try library.openNote(path).text(), "Latest")
        XCTAssertTrue(current.link(mention))
        XCTAssertEqual(other.text(), "See [[Alpha]]")
        current.userEdited(range: NSRange(location: 6, length: 0), replacement: " edit", newText: "Latest edit")
        XCTAssertNotNil(current.rename(to: "Beta"))
        XCTAssertEqual(current.path, "Beta.md.age")
        XCTAssertEqual(try library.openNote(current.path).text(), "Latest edit")
    }

    @MainActor
    func testRetiredEditorsCannotReattachAfterUnlock() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let data = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: data)
        }
        let password = "correct horse battery staple"
        let library = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        let entry = try library.createNote(in: "", title: "Windows")
        _ = try library.setUpEncryption(password: password, recoveryCode: false)
        let path = try library.encrypt(entry.path).path
        let stale = try MarkdownEditorModel(library: library, path: path)
        let moved = try MarkdownEditorModel(library: library, path: path)
        let draft = "Pending before lock"
        stale.userEdited(range: NSRange(location: 0, length: stale.text.utf16.count), replacement: draft, newText: draft)
        // Lock before the debounce fires. Both editors still hold the first session.
        try library.lockEncryption()
        try library.unlockEncryption(password: password)
        let current = try MarkdownEditorModel(library: library, path: path)
        XCTAssertEqual(current.text, draft)
        let latest = draft + " and saved after unlock"
        current.userEdited(range: NSRange(location: 0, length: draft.utf16.count), replacement: latest, newText: latest)
        current.saveNow()
        XCTAssertNil(current.errorMessage)

        stale.reloadFromNote()
        moved.followMove(to: path)
        for editor in [stale, moved] {
            editor.userEdited(range: NSRange(location: 0, length: 0), replacement: "Old", newText: "Old")
            editor.saveNow()
            XCTAssertTrue(editor.text.isEmpty)
            XCTAssertNotNil(editor.errorMessage)
            XCTAssertThrowsError(try editor.note.save())
        }
        XCTAssertEqual(try library.openNote(path).text(), latest)
        let reopened = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        try reopened.unlockEncryption(password: password)
        XCTAssertEqual(try reopened.openNote(path).text(), latest)
        XCTAssertNil(stale.rename(to: "Obsolete"))
    }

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
        XCTAssertThrowsError(try original.setText("Rejected whole edit"))
        XCTAssertThrowsError(try original.setTextInParts("Rejected partial edit"))
        XCTAssertTrue(original.text().isEmpty)
        XCTAssertThrowsError(try original.save(), "The previous session still accepts a save")
        let reopened = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        try reopened.unlockEncryption(password: "correct horse battery staple")
        XCTAssertEqual(try reopened.openNote(encrypted.path).text(), last)
    }
    #endif
}
