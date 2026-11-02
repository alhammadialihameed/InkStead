// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The app lock and locked notebooks (M9, UI-26 and PAG-25): the rules for
/// when the lock shows, the stored setting, which menu entry a notebook
/// gets, and the stub's locked notebooks.
@MainActor
final class AppLockTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "AppLockTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        StubEncryptionState.shared.reset()
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        StubEncryptionState.shared.reset()
        super.tearDown()
    }

    private func notebook(_ path: String, encrypted: Bool = false, locked: Bool = false) -> LibraryEntry {
        LibraryEntry(
            path: path, name: LibraryPath.stem(path), kind: .notebook, parent: LibraryPath.parent(path),
            modifiedMs: 0, createdMs: 0, size: 0, childCount: 0, notebookID: "b-1", encrypted: encrypted,
            locked: locked
        )
    }

    func testTheSettingReadsBackAndStartsOff() {
        XCTAssertEqual(AppLockRules.parse(nil), AppLockValue())
        XCTAssertEqual(AppLockRules.parse("{oops"), AppLockValue())
        let value = AppLockValue(on: true, afterMinutes: 5, quickCapture: false)
        XCTAssertEqual(AppLockRules.parse(AppLockRules.json(value)), value)
        // A choice that isn't offered rounds down, never up.
        XCTAssertEqual(AppLockRules.parse(#"{"on":true,"after":10}"#).afterMinutes, 5)
        XCTAssertEqual(AppLockAfter.allCases.map(\.rawValue), [0, 1, 5, 15])
        XCTAssertEqual(AppLockRules.key, "privacy.appLock")
    }

    func testItLocksOnStartAndAfterTheTimeAway() {
        let off = AppLockValue()
        XCTAssertFalse(AppLockRules.locksOnReturn(off, leftAt: nil))
        var on = AppLockValue(on: true, afterMinutes: 0, quickCapture: true)
        let left = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertTrue(AppLockRules.locksOnReturn(on, leftAt: nil))
        XCTAssertTrue(AppLockRules.locksOnReturn(on, leftAt: left, now: left))
        on.afterMinutes = 1
        XCTAssertFalse(AppLockRules.locksOnReturn(on, leftAt: left, now: left.addingTimeInterval(59)))
        XCTAssertTrue(AppLockRules.locksOnReturn(on, leftAt: left, now: left.addingTimeInterval(60)))
        XCTAssertTrue(AppLockRules.locksOnReturn(on, leftAt: left, now: left.addingTimeInterval(-5)))
    }

    func testTheAppSwitcherIsBlankWhileLockedOrWithALockedNotebook() {
        XCTAssertFalse(AppLockRules.hidesInAppSwitcher(AppLockValue(), lockedNotebookOpen: false))
        XCTAssertTrue(AppLockRules.hidesInAppSwitcher(AppLockValue(), lockedNotebookOpen: true))
        XCTAssertTrue(AppLockRules.hidesInAppSwitcher(AppLockValue(on: true), lockedNotebookOpen: false))
        XCTAssertTrue(AppLockRules.capturesWhileLocked(AppLockValue(on: true, quickCapture: true)))
        XCTAssertFalse(AppLockRules.capturesWhileLocked(AppLockValue(on: true, quickCapture: false)))
    }

    func testTheControllerLocksOnLaunchOnlyWhenOn() {
        XCTAssertFalse(AppLockController(defaults: defaults).isLocked)
        defaults.set(AppLockRules.json(AppLockValue(on: true, afterMinutes: 15)), forKey: AppLockRules.key)
        let controller = AppLockController(defaults: defaults)
        XCTAssertTrue(controller.isLocked)
        XCTAssertEqual(controller.value.afterMinutes, 15)
        controller.setQuickCapture(false)
        XCTAssertEqual(AppLockRules.parse(defaults.string(forKey: AppLockRules.key)).quickCapture, false)
        XCTAssertFalse(controller.capturesWhileLocked)
    }

    func testTheShieldGoesUpWhenLeavingWithALockedNotebook() {
        let controller = AppLockController(defaults: defaults)
        controller.willResignActive()
        XCTAssertFalse(controller.covers)
        controller.lockedNotebookOpen = true
        controller.didEnterBackground()
        XCTAssertTrue(controller.isShielded)
        controller.didBecomeActive()
        XCTAssertFalse(controller.covers)
    }

    func testTheMenuOffersLockOrRemoveLockOnNotebooks() {
        XCTAssertEqual(NotebookLockMenu.entry(for: notebook("Lab.ink")), .lock)
        XCTAssertEqual(NotebookLockMenu.entry(for: notebook("Lab.ink", encrypted: true)), .lock)
        XCTAssertEqual(NotebookLockMenu.entry(for: notebook("Lab.ink", encrypted: true, locked: true)), .removeLock)
        // The lock and its encryption go together.
        XCTAssertEqual(EncryptionMenu.entry(for: notebook("Lab.ink", encrypted: true, locked: true)), .none)
        XCTAssertEqual(EncryptionMenu.entry(for: notebook("Lab.ink", encrypted: true)), .decrypt)
        var note = notebook("Diary.md")
        note.kind = .note
        XCTAssertEqual(NotebookLockMenu.entry(for: note), .none)
    }

    func testStubLockedNotebookAsksEachTime() throws {
        let library = StubLibraryBackend()
        let book = try library.createNotebook(in: "", title: "Lab")
        XCTAssertEqual(library.notebookAccess(book.path), .open)
        XCTAssertThrowsError(try library.lockNotebook(book.path))
        _ = try library.setUpEncryption(password: "correct horse battery", recoveryCode: false)
        let locked = try library.lockNotebook(book.path)
        XCTAssertTrue(locked.locked && locked.encrypted)
        XCTAssertEqual(library.encryptionInfo().lockedNotebooks, [book.path])
        XCTAssertEqual(library.notebookAccess(book.path), .open)
        try library.lockNotebooks()
        XCTAssertEqual(library.notebookAccess(book.path), .authenticate)
        XCTAssertThrowsError(try library.openNotebook(id: locked.notebookID!)) {
            XCTAssertEqual(EncryptionFailure($0), .locked)
        }
        XCTAssertThrowsError(try library.removeNotebookLock(book.path))
        try library.grantNotebook(book.path)
        _ = try library.openNotebook(id: locked.notebookID!)
        try library.lockEncryption()
        XCTAssertEqual(library.notebookAccess(book.path), .unlock)
        try library.unlockEncryption(password: "correct horse battery")
        XCTAssertEqual(library.notebookAccess(book.path), .authenticate)
        try library.grantNotebook(book.path)
        let plain = try library.removeNotebookLock(book.path)
        XCTAssertFalse(plain.locked || plain.encrypted)
    }

    func testAClosedLockedNotebookHidesItsTitleUntilItOpens() throws {
        let library = StubLibraryBackend()
        let book = try library.createNotebook(in: "", title: "Lab")
        _ = try library.setUpEncryption(password: "correct horse battery", recoveryCode: false)
        _ = try library.lockNotebook(book.path)
        XCTAssertFalse(try library.item(book.path).titleHidden)
        try library.lockNotebooks()
        let hidden = try library.item(book.path)
        XCTAssertTrue(hidden.titleHidden)
        XCTAssertEqual(hidden.shownName, EL.tr("Locked notebook"))
        // Typing its name doesn't find it: that would give the title away.
        XCTAssertFalse(try library.quickSwitch("Lab", limit: 10).contains { $0.path == book.path })
        XCTAssertFalse(library.encryptionInfo().showLockedTitles)
        try library.setShowLockedTitles(true)
        XCTAssertTrue(library.encryptionInfo().showLockedTitles)
        XCTAssertFalse(try library.item(book.path).titleHidden)
        try library.setShowLockedTitles(false)
        try library.grantNotebook(book.path)
        XCTAssertEqual(try library.item(book.path).shownName, "Lab")
    }
}
