// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
import XCTest
@testable import Inkstead
#if canImport(InksteadCore)
import InksteadCore
#endif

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

    func testTheControllerLocksOnLaunchOnlyWhenOn() async {
        XCTAssertFalse(AppLockController(defaults: defaults).isLocked)
        defaults.set(AppLockRules.json(AppLockValue(on: true, afterMinutes: 15)), forKey: AppLockRules.key)
        let controller = AppLockController(defaults: defaults)
        XCTAssertTrue(controller.isLocked)
        XCTAssertEqual(controller.value.afterMinutes, 15)
        await controller.setQuickCapture(false)
        XCTAssertEqual(AppLockRules.parse(defaults.string(forKey: AppLockRules.key)).quickCapture, false)
        XCTAssertFalse(controller.capturesWhileLocked)
    }

    /// The recovery code on screen covers the app switcher's picture even with the app lock off.
    func testTheShieldGoesUpWhileASecretIsOnScreen() {
        let controller = AppLockController(defaults: defaults)
        controller.secretShown()
        controller.setScenePhase(.foregroundInactive, for: "first")
        XCTAssertTrue(controller.isShielded)
        controller.setScenePhase(.foregroundActive, for: "first")
        controller.secretHidden()
        controller.secretHidden()
        XCTAssertEqual(controller.sensitiveScreens, 0, "never below zero")
        controller.setScenePhase(.foregroundInactive, for: "first")
        XCTAssertFalse(controller.covers)
    }

    func testTheShieldGoesUpWhenLeavingWithALockedNotebook() {
        let controller = AppLockController(defaults: defaults)
        controller.setScenePhase(.foregroundInactive, for: "first")
        XCTAssertFalse(controller.covers)
        controller.lockedNotebookOpen = true
        controller.setScenePhase(.background, for: "first")
        XCTAssertTrue(controller.isShielded)
        controller.setScenePhase(.foregroundActive, for: "first")
        XCTAssertFalse(controller.covers)
    }

    func testOneSceneLeavingDoesNotStartTheTimerOrCoverAnActiveScene() async {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let controller = lockedController(after: 1)
        controller.setScenePhase(.foregroundActive, for: "first", now: start)
        controller.setScenePhase(.foregroundActive, for: "second", now: start)
        await unlock(controller)

        controller.setScenePhase(.foregroundInactive, for: "first", now: start)
        controller.setScenePhase(.background, for: "first", now: start)
        XCTAssertTrue(controller.coversScene("first"))
        XCTAssertFalse(controller.coversScene("second"))
        XCTAssertTrue(controller.allowsSensitiveUI)

        controller.setScenePhase(.foregroundInactive, for: "first", now: start.addingTimeInterval(600))
        controller.setScenePhase(.foregroundActive, for: "first", now: start.addingTimeInterval(601))
        XCTAssertFalse(controller.isLocked)
        XCTAssertFalse(controller.coversScene("first"))
        XCTAssertFalse(controller.coversScene("second"))
    }

    func testAllScenesLockTogetherAtEachTimeoutOrAfterTheClockGoesBack() async {
        let start = Date(timeIntervalSince1970: 1_000_000)
        for minutes in [1, 5, 15] {
            for away in [Double(minutes * 60 - 1), Double(minutes * 60), -1] {
                let controller = lockedController(after: minutes)
                controller.setScenePhase(.foregroundActive, for: "first", now: start)
                controller.setScenePhase(.foregroundActive, for: "second", now: start)
                await unlock(controller)

                controller.setScenePhase(.background, for: "first", now: start)
                let departure = start.addingTimeInterval(30)
                controller.setScenePhase(.foregroundInactive, for: "second", now: departure)
                XCTAssertFalse(controller.isLocked)
                controller.setScenePhase(.background, for: "second", now: departure)
                controller.setScenePhase(.background, for: "first", now: departure.addingTimeInterval(1))

                let returned = departure.addingTimeInterval(away)
                let shouldLock = away < 0 || away >= Double(minutes * 60)
                controller.setScenePhase(.foregroundInactive, for: "second", now: returned)
                XCTAssertEqual(controller.isLocked, shouldLock, "\(minutes) minutes, \(away) seconds away")
                XCTAssertTrue(controller.coversScene("first"))
                XCTAssertTrue(controller.coversScene("second"))
                controller.setScenePhase(.foregroundActive, for: "second", now: returned)
                XCTAssertEqual(controller.coversScene("second"), shouldLock)
                controller.setScenePhase(.foregroundActive, for: "first", now: returned)
                XCTAssertEqual(controller.coversScene("first"), shouldLock)
                XCTAssertEqual(controller.coversScene("second"), shouldLock)

                if shouldLock { await unlock(controller) }
                XCTAssertFalse(controller.coversScene("first"))
                XCTAssertFalse(controller.coversScene("second"))
            }
        }
    }

    func testInactiveAndDisconnectedScenesDoNotExtendTheTimeAway() async {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let controller = lockedController(after: 1)
        controller.setScenePhase(.foregroundActive, for: "first", now: start)
        controller.setScenePhase(.foregroundActive, for: "second", now: start)
        await unlock(controller)

        controller.setScenePhase(.foregroundInactive, for: "first", now: start)
        controller.setScenePhase(.background, for: "second", now: start)
        controller.setScenePhase(.foregroundActive, for: "first", now: start.addingTimeInterval(80))
        XCTAssertFalse(controller.isLocked, "A system sheet does not start the timer")

        let disconnected = start.addingTimeInterval(90)
        controller.setScenePhase(nil, for: "first", now: disconnected)
        controller.setScenePhase(nil, for: "second", now: disconnected.addingTimeInterval(45))
        controller.setScenePhase(.foregroundInactive, for: "new", now: disconnected.addingTimeInterval(60))
        XCTAssertTrue(controller.isLocked, "Closing a background scene does not restart the timer")
        controller.setScenePhase(.foregroundActive, for: "new")
        XCTAssertTrue(controller.coversScene("new"))
        await unlock(controller)
        XCTAssertFalse(controller.coversScene("new"))
    }

    func testLockWindowHidesContentAndRestoresItsAccessibility() {
        let window = UIWindow(frame: .zero)
        let host = UIViewController()
        let cover = AppLockWindow(window: window, host: host)
        let library = UIWindow(frame: .zero)
        library.isHidden = false
        let sheet = UIWindow(frame: .zero)
        sheet.accessibilityElementsHidden = true
        sheet.isHidden = false
        let alreadyHidden = UIWindow(frame: .zero)

        // The snapshot cover may already be visible when the app locks on return.
        cover.update(covered: true, locked: false, active: false)
        XCTAssertFalse(library.isHidden)
        cover.update(covered: true, locked: true, active: false)
        for other in [library, sheet, alreadyHidden] { cover.isolate(other, active: false) }
        XCTAssertFalse(window.isHidden)
        XCTAssertTrue(window.accessibilityViewIsModal)
        XCTAssertTrue(host.view.accessibilityViewIsModal)
        XCTAssertFalse(window.accessibilityElementsHidden)
        XCTAssertTrue(library.isHidden)
        XCTAssertTrue(library.accessibilityElementsHidden)
        // A window that UIKit shows again while locked is isolated again.
        library.isHidden = false
        cover.isolate(library, active: false)
        XCTAssertTrue(library.isHidden)

        cover.update(covered: false, locked: false, active: false)
        XCTAssertTrue(window.isHidden)
        XCTAssertFalse(library.isHidden)
        XCTAssertFalse(library.accessibilityElementsHidden)
        XCTAssertFalse(sheet.isHidden)
        XCTAssertTrue(sheet.accessibilityElementsHidden)
        XCTAssertTrue(alreadyHidden.isHidden)
    }

    func testPairingRequestWaitsForUnlockAndCannotBeAnsweredWhileLocked() async throws {
        let controller = lockedController()
        let library = StubLibraryBackend()
        _ = try library.enableSync(serverURL: "https://sync.example.org", deviceName: "Test iPad", platform: "ipados")
        let request = PairingRequestInfo(id: "test-request-1", deviceName: "Test iPhone", platform: "ios", confirmCode: "123456")
        locked { library.syncState.request = request }
        let store = LibraryStore(backend: library)
        store.pairingRequest = request

        XCTAssertFalse(controller.allowsSensitiveUI)
        for accept in [true, false] {
            let sent = try await store.answerPairing(request, accept: accept, lock: controller)
            XCTAssertFalse(sent)
            XCTAssertEqual(library.pairingRequest(), request)
        }

        await unlock(controller)
        XCTAssertTrue(controller.allowsSensitiveUI)
        var staleRequest = request
        staleRequest.confirmCode = "654321"
        let staleSent = try await store.answerPairing(staleRequest, accept: true, lock: controller)
        XCTAssertFalse(staleSent)
        XCTAssertEqual(library.pairingRequest(), request)
        let sent = try await store.answerPairing(request, accept: true, lock: controller)
        XCTAssertTrue(sent)
        XCTAssertNil(library.pairingRequest())
    }

    func testJoinAnswerWorkerRechecksTheLockBeforeSending() async throws {
        let controller = lockedController()
        let store = LibraryStore(backend: StubLibraryBackend())
        let sentWhileLocked = try await store.answerJoinRequest(id: "request", accept: true, lock: controller)
        XCTAssertFalse(sentWhileLocked)

        await unlock(controller)
        let answers = controller.requestAnswers
        XCTAssertTrue(controller.allowsSensitiveUI)
        // A scheduled answer reaches the worker only after the app has left the screen.
        controller.setScenePhase(.foregroundActive, for: "first")
        controller.setScenePhase(.background, for: "first")
        let sentAfterLeaving = await Task.detached {
            answers.sendIfAllowed { XCTFail("The locked worker sent an answer") }
        }.value
        XCTAssertFalse(sentAfterLeaving)
        controller.setScenePhase(.foregroundActive, for: "first")
        XCTAssertTrue(controller.isLocked)
        await unlock(controller)
        let sentAfterUnlock = try await store.answerJoinRequest(id: "request", accept: false, lock: controller)
        XCTAssertTrue(sentAfterUnlock)
    }

    func testExternalDisplaysAreCoveredAtLaunchAndWhenTheAppLocksAgain() async throws {
        let controller = lockedController()
        let first = UIWindow(frame: .zero)
        controller.installExternalCover(first)
        XCTAssertFalse(first.isHidden)
        XCTAssertTrue(try XCTUnwrap(first.rootViewController?.view.backgroundColor).isEqual(UIColor.black))
        XCTAssertFalse(first.isKeyWindow)

        await unlock(controller)
        let second = UIWindow(frame: .zero)
        controller.installExternalCover(second)
        XCTAssertTrue(first.isHidden)
        XCTAssertTrue(second.isHidden)

        controller.setScenePhase(.foregroundActive, for: "first")
        controller.setScenePhase(.background, for: "first")
        controller.setScenePhase(.foregroundActive, for: "first")
        XCTAssertTrue(controller.isLocked)
        for cover in [first, second] {
            XCTAssertFalse(cover.isHidden)
            XCTAssertFalse(cover.isKeyWindow)
        }
        await unlock(controller)
        XCTAssertTrue(first.isHidden)
        XCTAssertTrue(second.isHidden)
    }

    func testExportCompletionStaysPendingUntilUnlock() async {
        let controller = lockedController()
        var result: URL?
        let source = Binding(get: { result }, set: { result = $0 })
        let hasResult = Binding(get: { result != nil }, set: { if !$0 { result = nil } })
        let itemSheet = controller.protectedPresentation(source, blocked: nil)
        let flagSheet = controller.protectedPresentation(hasResult, blocked: false)
        let file = URL(fileURLWithPath: "/tmp/export.pdf")

        result = file
        XCTAssertNil(itemSheet.wrappedValue)
        XCTAssertFalse(flagSheet.wrappedValue)
        itemSheet.wrappedValue = nil
        flagSheet.wrappedValue = false
        XCTAssertEqual(result, file)

        await unlock(controller)
        let unlockedSheet = controller.protectedPresentation(source, blocked: nil)
        XCTAssertEqual(unlockedSheet.wrappedValue, file)
        XCTAssertTrue(controller.protectedPresentation(hasResult, blocked: false).wrappedValue)
        controller.setScenePhase(.foregroundInactive, for: "first")
        XCTAssertNil(unlockedSheet.wrappedValue, "A previously open binding must recheck the lock")
        controller.setScenePhase(.foregroundActive, for: "first")
        unlockedSheet.wrappedValue = nil
        XCTAssertNil(result)
    }

    private func lockedController(after: Int = 0) -> AppLockController {
        defaults.set(AppLockRules.json(AppLockValue(on: true, afterMinutes: after)), forKey: AppLockRules.key)
        return AppLockController(defaults: defaults)
    }

    private func unlock(_ controller: AppLockController) async {
        let key = "applock.fakeAuth"
        let previous = UserDefaults.standard.object(forKey: key)
        UserDefaults.standard.set(true, forKey: key)
        defer { UserDefaults.standard.set(previous, forKey: key) }
        await controller.unlock()
        XCTAssertFalse(controller.isLocked)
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

    #if canImport(InksteadCore)
    /// The same steps with the real core (ROADMAP, app lock): a closed locked
    /// notebook reads "Locked notebook" in the library, Recent, the quick
    /// switcher, search, the graph and its tab, until it is opened.
    func testCoreHidesALockedNotebooksTitleEverywhere() throws {
        // scrypt runs at the real work factor: a few seconds in a debug build.
        let temp = FileManager.default.temporaryDirectory
        let root = temp.appending(path: "lock-\(UUID().uuidString)")
        let data = temp.appending(path: "lock-data-\(UUID().uuidString)")
        let cache = temp.appending(path: "lock-cache-\(UUID().uuidString)")
        defer { [root, data, cache].forEach { try? FileManager.default.removeItem(at: $0) } }
        let library = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        _ = try library.attachIndex(cacheDir: cache.path(percentEncoded: false))
        _ = try library.createFolder(in: "", name: "Private")
        let book = try library.createNotebook(in: "Private", title: "Lab")
        let index = try library.createNote(in: "", title: "Index")
        let note = try library.openNote(index.path)
        try note.setText("See [[\(book.path)]].\n")
        try note.save()
        _ = try library.setUpEncryption(password: "correct horse battery staple", recoveryCode: false)
        _ = try library.lockNotebook(book.path)
        try library.markOpened(book.path)
        try library.lockNotebooks()
        _ = try library.reindex()

        let hidden = EL.tr("Locked notebook")
        XCTAssertEqual(try library.item(book.path).shownName, hidden)
        XCTAssertEqual(try library.listFolder("Private", sort: SortSpec()).first { $0.path == book.path }?.shownName, hidden)
        XCTAssertEqual(try library.recent(limit: 10).first { $0.path == book.path }?.shownName, hidden)
        XCTAssertFalse(try library.quickSwitch("Lab", limit: 10).contains { $0.path == book.path })
        XCTAssertTrue(try library.search("Lab", limit: 10).allSatisfy { $0.path == index.path })
        let node = try XCTUnwrap(library.localGraph(index.path, options: NoteGraphOptions()).nodes.first { $0.path == book.path })
        XCTAssertEqual(node.shownTitle, hidden)
        // The tab's title comes from the same item, for the notebooks the core lists as locked.
        XCTAssertEqual(library.encryptionInfo().lockedNotebooks, [book.path])

        try library.grantNotebook(book.path)
        XCTAssertEqual(try library.item(book.path).shownName, "Lab")
        XCTAssertEqual(try library.quickSwitch("Lab", limit: 10).map(\.path), [book.path])
        try library.lockNotebooks()
        try library.setShowLockedTitles(true)
        XCTAssertEqual(try library.item(book.path).shownName, "Lab")
        XCTAssertEqual(try library.localGraph(index.path, options: NoteGraphOptions()).nodes.first { $0.path == book.path }?.shownTitle, "Lab")
    }
    #endif
}
