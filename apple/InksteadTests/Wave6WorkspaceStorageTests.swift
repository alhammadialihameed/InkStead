// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UIKit
import XCTest
@testable import Inkstead

/// Unit tests for Apple Wave 6C — Flow 13:
/// Workspace (Scroll together, Close all tabs, Group notes), Share menu (Copy link to this item, Export this page…),
/// Errors (Copy details, View list, Try these again), Storage full (Free up space, Inkstead's cache, Largest items),
/// Home-screen icon actions (New handwritten note, New voice note), and Quick capture (Move to a folder).
@MainActor
final class Wave6WorkspaceStorageTests: XCTestCase {

    private func freshDefaults(_ name: String = #function) -> UserDefaults {
        let suite = "org.inkstead.tests.wave6c.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }

    // MARK: - 1. Workspace: Scroll together, Close all tabs, Group notes

    func testWorkspaceScrollTogetherSyncsAcrossSplitPanesAndDisablesOnUnsplit() {
        let defaults = freshDefaults()
        let model = WorkspaceModel(defaults: defaults)
        model.open(.note(path: "a.md", line: nil), path: "a.md")
        model.open(.note(path: "b.md", line: nil), path: "b.md")
        let aID = model.tabs[0].id
        let bID = model.tabs[1].id

        // Without split view, Scroll together cannot activate.
        model.setScrollTogether(true)
        XCTAssertFalse(model.scrollTogether)

        // Open split view and turn on Scroll together.
        model.openBeside(aID)
        XCTAssertEqual(model.activeID, bID)
        XCTAssertEqual(model.splitID, aID)
        model.toggleScrollTogether()
        XCTAssertTrue(model.scrollTogether)

        // Reporting scroll from active broadcasts to split partner, clamped to 0...1.
        model.reportScroll(from: bID, fraction: 0.65)
        XCTAssertEqual(model.peerScrollFraction(for: aID) ?? -1, 0.65, accuracy: 1e-6)
        XCTAssertNil(model.peerScrollFraction(for: bID))

        model.reportScroll(from: aID, fraction: 1.5)
        XCTAssertEqual(model.peerScrollFraction(for: bID) ?? -1, 1.0, accuracy: 1e-6)

        // Closing split disables Scroll together.
        model.closeSplit()
        XCTAssertFalse(model.scrollTogether)
        XCTAssertNil(model.syncedScroll)
    }

    func testWorkspaceCloseAllTabsClearsTabsSplitPipAndGroups() {
        let defaults = freshDefaults()
        let backend = StubLibraryBackend()
        let model = WorkspaceModel(backend: backend, defaults: defaults)
        model.open(.note(path: "a.md", line: nil), path: "a.md")
        model.open(.note(path: "b.md", line: nil), path: "b.md")
        model.open(.note(path: "c.md", line: nil), path: "c.md")
        model.openBeside(model.tabs[0].id)
        model.float(model.tabs[1].id)
        model.setScrollTogether(true)
        _ = model.groupTabs(model.tabs.map(\.id), named: "Study")

        model.closeAll()

        XCTAssertTrue(model.tabs.isEmpty)
        XCTAssertNil(model.activeID)
        XCTAssertNil(model.splitID)
        XCTAssertNil(model.pipID)
        XCTAssertFalse(model.scrollTogether)
        XCTAssertTrue(model.groups.isEmpty)
    }

    func testWorkspaceGroupNotesCreatesMovesRenamesAndPersists() {
        let defaults = freshDefaults()
        let backend = StubLibraryBackend()
        let model = WorkspaceModel(backend: backend, window: "win-group-test", defaults: defaults)
        model.open(.note(path: "Work/a.md", line: nil), path: "Work/a.md")
        model.open(.note(path: "Work/b.md", line: nil), path: "Work/b.md")
        model.open(.note(path: "c.md", line: nil), path: "c.md")

        let created = model.groupTabs([model.tabs[0].id, model.tabs[1].id], named: "  Research  ")
        XCTAssertNotNil(created)
        XCTAssertEqual(created?.name, "Research")
        XCTAssertEqual(model.group(for: "Work/a.md")?.id, created?.id)
        XCTAssertEqual(model.group(for: "Work/b.md")?.id, created?.id)
        XCTAssertNil(model.group(for: "c.md"))

        // Add third tab and rename group.
        model.addTab(model.tabs[2].id, toGroup: created!.id)
        XCTAssertEqual(model.group(for: "c.md")?.id, created?.id)
        model.renameGroup(created!.id, to: "Project X")
        XCTAssertEqual(model.group(for: "Work/a.md")?.name, "Project X")

        // Moving folder updates paths in group.
        model.moved(from: "Work", to: "Archive/Work")
        XCTAssertEqual(model.group(for: "Archive/Work/a.md")?.name, "Project X")

        // Restore into a second model brings persisted groups back.
        let restored = WorkspaceModel(window: "win-group-test", defaults: defaults)
        restored.restore(from: backend) { path in .note(path: path, line: nil) }
        XCTAssertEqual(restored.group(for: "Archive/Work/a.md")?.name, "Project X")

        // Remove one tab from group and ungroup the rest.
        restored.removeTabFromGroup(restored.tabs[0].id)
        XCTAssertNil(restored.group(for: restored.tabs[0].path))
        restored.ungroup(created!.id)
        XCTAssertTrue(restored.groups.isEmpty)
    }

    // MARK: - 2. Share menu: Copy link to this item, Export this page…

    func testItemLinkRoundTripsPathAndOptionalPage() {
        let noteURL = ItemLink.url(path: "Folder/My Note.md")
        XCTAssertNotNil(noteURL)
        XCTAssertEqual(noteURL?.scheme, "inkstead")
        XCTAssertEqual(noteURL?.host, "open")
        let parsedNote = noteURL.flatMap(ItemLink.parse)
        XCTAssertEqual(parsedNote, ItemLink.Target(path: "Folder/My Note.md", page: nil))

        let pageURL = ItemLink.url(path: "Notebooks/Physics.ink", page: "page-42")
        let parsedPage = pageURL.flatMap(ItemLink.parse)
        XCTAssertEqual(parsedPage, ItemLink.Target(path: "Notebooks/Physics.ink", page: "page-42"))

        XCTAssertNil(ItemLink.url(path: ""))
        XCTAssertNil(ItemLink.parse(URL(string: "https://example.com/open?path=a.md")!))
        XCTAssertNil(ItemLink.parse(URL(string: "inkstead://open")!))
    }

    func testItemLinkCopyAndKnowledgeActionsHandleOpenURL() {
        let pasteboard = UIPasteboard.withUniqueName()
        let copied = ItemLink.copy(path: "Notes/Today.md", page: "3", pasteboard: pasteboard)
        XCTAssertNotNil(copied)
        XCTAssertEqual(pasteboard.string, copied)

        let actions = KnowledgeActions()
        let handled = actions.handle(URL(string: copied!)!)
        XCTAssertTrue(handled)
        XCTAssertEqual(actions.request, .openItem(path: "Notes/Today.md", page: "3"))
    }

    func testCanvasSheetDistinguishesExportAndExportPage() {
        XCTAssertNotEqual(CanvasSheet.export, CanvasSheet.exportPage)
        XCTAssertNotEqual(CanvasSheet.export.id, CanvasSheet.exportPage.id)
    }

    // MARK: - 3. Errors: Copy details; many errors: View list, Try these again

    func testErrorDetailsRedactsSecretsAndIncludesDiagnostics() {
        let raw = "Sync failed: Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.secret token=abc123 password=myPass k=privkey AGE-SECRET-KEY-1ABCDEF123456"
        let redacted = ErrorDetails.redact(raw)

        XCTAssertFalse(redacted.contains("eyJhbGciOiJIUzI1NiJ9"))
        XCTAssertFalse(redacted.contains("abc123"))
        XCTAssertFalse(redacted.contains("myPass"))
        XCTAssertFalse(redacted.contains("privkey"))
        XCTAssertFalse(redacted.contains("AGE-SECRET-KEY-1ABCDEF123456"))
        XCTAssertTrue(redacted.contains("[redacted]"))

        let error = NSError(domain: "org.inkstead.test", code: 42, userInfo: [NSLocalizedDescriptionKey: raw])
        let details = error.diagnosticDetails
        XCTAssertTrue(details.contains("Domain: org.inkstead.test (42)"))
        XCTAssertTrue(details.contains("App: Inkstead"))
        XCTAssertFalse(details.contains("myPass"))
    }

    func testAppErrorQueueMergesManyErrorsAndRunsRetryActions() {
        let queue = AppErrorQueue()
        var retriedFirst = false
        var retriedSecond = false

        let e1 = queue.record(title: "Sync failed", message: "Could not reach server", retry: { retriedFirst = true })
        XCTAssertFalse(queue.hasMany)
        XCTAssertTrue(queue.hasRetryable)

        _ = queue.record(title: "Export failed", message: "Disk full", retry: { retriedSecond = true })
        _ = queue.record(title: "Import note", message: "Unsupported format", retry: nil)
        XCTAssertTrue(queue.hasMany)
        XCTAssertEqual(queue.count, 3)

        let pasteboard = UIPasteboard.withUniqueName()
        let copiedSingle = queue.copyDetails(for: e1, pasteboard: pasteboard)
        XCTAssertTrue(copiedSingle.contains("Could not reach server"))
        XCTAssertEqual(pasteboard.string, copiedSingle)

        let copiedAll = queue.copyAllDetails(pasteboard: pasteboard)
        XCTAssertTrue(copiedAll.contains("Disk full"))
        XCTAssertTrue(copiedAll.contains("Unsupported format"))

        // "Try these again" runs all retryable actions and removes them, leaving non-retryable entry.
        let retriedCount = queue.retryAll()
        XCTAssertEqual(retriedCount, 2)
        XCTAssertTrue(retriedFirst)
        XCTAssertTrue(retriedSecond)
        XCTAssertEqual(queue.count, 1)
        XCTAssertFalse(queue.hasRetryable)
    }

    // MARK: - 4. Storage full: Free up space, Inkstead's cache, Largest items

    func testStorageInspectorMeasuresCacheAndLargestItemsSortedDescending() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("inkstead-storage-test-\(UUID().uuidString)")
        let libraryDir = root.appendingPathComponent("Library")
        let cacheDir = root.appendingPathComponent("Cache")
        try fm.createDirectory(at: libraryDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        addTeardownBlock { try? fm.removeItem(at: root) }

        try Data(repeating: 0xAA, count: 4_096).write(to: cacheDir.appendingPathComponent("thumb.bin"))
        try Data(repeating: 0x11, count: 1_024).write(to: libraryDir.appendingPathComponent("small.md"))
        try Data(repeating: 0x22, count: 16_384).write(to: libraryDir.appendingPathComponent("big.pdf"))

        let entries = [
            LibraryEntry(path: "small.md", name: "small", kind: .note, parent: "", modifiedMs: 0, createdMs: 0, size: 1_024, childCount: 0, notebookID: nil),
            LibraryEntry(path: "big.pdf", name: "big.pdf", kind: .file, parent: "", modifiedMs: 0, createdMs: 0, size: 16_384, childCount: 0, notebookID: nil),
        ]

        let snapshot = StorageInspector.scan(libraryRoot: libraryDir, cacheRoots: [cacheDir], entries: entries)
        XCTAssertGreaterThanOrEqual(snapshot.cacheBytes, 4_096)
        XCTAssertGreaterThanOrEqual(snapshot.libraryBytes, 17_408)
        XCTAssertEqual(snapshot.largestItems.map(\.path), ["big.pdf", "small.md"])
    }

    func testStorageInspectorClearCacheNeverTouchesLibraryFiles() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("inkstead-clear-test-\(UUID().uuidString)")
        let libraryDir = root.appendingPathComponent("Library")
        let cacheDir = root.appendingPathComponent("Cache")
        try fm.createDirectory(at: libraryDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        addTeardownBlock { try? fm.removeItem(at: root) }

        let noteURL = libraryDir.appendingPathComponent("keep-me.md")
        try Data("User note".utf8).write(to: noteURL)
        let cacheFile = cacheDir.appendingPathComponent("temp-export.pdf")
        try Data(repeating: 0xFF, count: 8_192).write(to: cacheFile)

        // Even if the library directory is mistakenly passed in cache roots, clearCache refuses to touch it.
        let freed = StorageInspector.clearCache(in: [cacheDir, libraryDir], excludingLibraryRoot: libraryDir)
        XCTAssertGreaterThanOrEqual(freed, 8_192)
        XCTAssertFalse(fm.fileExists(atPath: cacheFile.path))
        XCTAssertTrue(fm.fileExists(atPath: noteURL.path), "User notes must never be deleted when clearing cache")
    }

    func testLibraryStoreOpensStorageSheetAfterCoverCloses() {
        let store = LibraryStore()
        store.presented = .file(URL(fileURLWithPath: "/tmp/doc.pdf"))
        var closed = false
        store.openStorageSheetAfterClosing { closed = true }
        XCTAssertTrue(closed)
        XCTAssertNil(store.presented)
        XCTAssertFalse(store.showsStorageSheet)
        XCTAssertTrue(store.storageSheetAfterClose)

        store.openItemsClosed()
        XCTAssertTrue(store.showsStorageSheet)
        XCTAssertFalse(store.storageSheetAfterClose)
    }

    // MARK: - 5. Home-screen icon actions: New handwritten note, New voice note

    func testHomeQuickActionsExposeBothShortcutItems() {
        let items = HomeQuickActions.shortcutItems()
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items.map(\.type), [
            HomeQuickAction.newHandwrittenNote.rawValue,
            HomeQuickAction.newVoiceNote.rawValue,
        ])
    }

    func testHomeQuickActionsRouteWhenUnlocked() {
        let waiting = WaitingRequests(defaults: freshDefaults(), key: "test.waiting.unlocked")
        let actions = KnowledgeActions()
        var posted: [AssistantRequest] = []

        XCTAssertTrue(HomeQuickActions.handle(
            .newHandwrittenNote,
            lockedNow: false,
            waiting: waiting,
            actions: actions,
            postAssistant: { posted.append($0) }
        ))
        XCTAssertEqual(actions.request, .capture(kind: "notebook", via: "shortcut"))
        XCTAssertTrue(waiting.items.isEmpty)

        XCTAssertTrue(HomeQuickActions.handle(
            .newVoiceNote,
            lockedNow: false,
            waiting: waiting,
            actions: actions,
            postAssistant: { posted.append($0) }
        ))
        XCTAssertEqual(posted, [.record])
        XCTAssertTrue(waiting.items.isEmpty)
    }

    func testHomeQuickActionsQueueBehindAppLockWhenLocked() {
        let waiting = WaitingRequests(defaults: freshDefaults(), key: "test.waiting.locked")
        let actions = KnowledgeActions()
        var posted: [AssistantRequest] = []

        XCTAssertTrue(HomeQuickActions.handle(
            .newHandwrittenNote,
            lockedNow: true,
            waiting: waiting,
            actions: actions,
            postAssistant: { posted.append($0) }
        ))
        XCTAssertTrue(HomeQuickActions.handle(
            .newVoiceNote,
            lockedNow: true,
            waiting: waiting,
            actions: actions,
            postAssistant: { posted.append($0) }
        ))

        XCTAssertNil(actions.request)
        XCTAssertTrue(posted.isEmpty)
        XCTAssertEqual(waiting.items, [
            .capture(kind: "notebook", via: "shortcut"),
            .record,
        ])
    }

    // MARK: - 6. Quick capture: Move to a folder

    func testQuickCaptureFilingListsFoldersAndMovesCapturedItem() throws {
        let backend = StubLibraryBackend()
        let projects = try backend.createFolder(in: "", name: "Projects")
        _ = try backend.createFolder(in: projects.path, name: "2026")
        let captured = try backend.createNote(in: "", title: "Quick Idea")

        let folders = QuickCaptureFiling.folders(in: backend)
        XCTAssertTrue(folders.contains(where: { $0.path == "Projects" }))
        XCTAssertTrue(folders.contains(where: { $0.path == "Projects/2026" }))

        let moved = try QuickCaptureFiling.move(captured, toFolder: "Projects/2026", using: backend)
        XCTAssertEqual(moved.parent, "Projects/2026")
        XCTAssertTrue(moved.path.hasPrefix("Projects/2026/"))
    }
}
