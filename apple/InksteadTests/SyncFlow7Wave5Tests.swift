// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Flow 7 Wave 5C: Move to another server (SYN-27), Device details with
/// fingerprint (SYN-07), Diagnostics › Recent notices, and a real Rust-core
/// roundtrip through `CoreBridge`.
@MainActor
final class SyncFlow7Wave5Tests: XCTestCase {
    private var backend: StubLibraryBackend!
    private var store: LibraryStore!

    override func setUp() async throws {
        try await super.setUp()
        TestLanguage.pinEnglish(for: self)
        backend = StubLibraryBackend()
        _ = try backend.enableSync(
            serverURL: "https://old.example.org",
            deviceName: "Study iPad",
            platform: "ipados"
        )
        store = LibraryStore(backend: backend)
        await store.updateSyncStatus()
    }

    override func tearDown() async throws {
        store = nil
        backend = nil
        try await super.tearDown()
    }

    // MARK: Move to another server (SYN-27)

    func testMoveServerValidationNormalizesAndRejectsSameServer() {
        XCTAssertEqual(MoveSyncServerValidation.normalizedURL("  new.example.org/  "), "https://new.example.org")
        XCTAssertTrue(MoveSyncServerValidation.isSameServer("https://OLD.example.org/", current: "https://old.example.org"))
        XCTAssertFalse(MoveSyncServerValidation.canMove(server: "https://old.example.org", current: "https://old.example.org", isMoving: false))
        XCTAssertFalse(MoveSyncServerValidation.canMove(server: "", current: "https://old.example.org", isMoving: false))
        XCTAssertFalse(MoveSyncServerValidation.canMove(server: "https://new.example.org", current: "https://old.example.org", isMoving: true))
        XCTAssertTrue(MoveSyncServerValidation.canMove(server: "new.example.org", current: "https://old.example.org", isMoving: false))
    }

    func testMoveServerSucceedsAndRecordsNotice() async throws {
        let result = try await store.moveSyncServer(
            serverURL: "https://new.example.org",
            inviteToken: "INVITE-123",
            deleteFromOldServer: true
        )
        XCTAssertEqual(result.previousServer, "https://old.example.org")
        XCTAssertEqual(result.newServer, "https://new.example.org")
        XCTAssertTrue(result.oldServerDeleted)
        XCTAssertNil(result.oldServerDeleteError)
        XCTAssertEqual(store.syncInfo.server, "https://new.example.org")

        let notices = await store.syncNotices()
        XCTAssertEqual(notices.first?.code, "server_moved")
        XCTAssertEqual(notices.first?.level, .info)
    }

    func testMoveServerReportsUnmovableFilesAndRetriesOldServerDelete() async throws {
        locked {
            backend.syncState.unmovableFiles = ["Physics/Lab.pdf", "History/Scan.pdf"]
            backend.syncState.oldServerDeleteError = "Old server timed out"
        }

        let result = try await store.moveSyncServer(
            serverURL: "https://new.example.org",
            inviteToken: nil,
            deleteFromOldServer: true
        )
        XCTAssertEqual(result.unmovableFiles, ["Physics/Lab.pdf", "History/Scan.pdf"])
        XCTAssertFalse(result.oldServerDeleted)
        XCTAssertEqual(result.oldServerDeleteError, "Old server timed out")

        // Retry still fails while old server reports an error.
        do {
            try await store.deleteOldSyncServer(oldServerURL: "https://old.example.org")
            XCTFail("Expected old server delete to fail while error is injected")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("timed out"))
        }

        // Clear injected error and retry succeeds.
        locked { backend.syncState.oldServerDeleteError = nil }
        try await store.deleteOldSyncServer(oldServerURL: "https://old.example.org")

        let notices = await store.syncNotices()
        XCTAssertEqual(notices.first?.code, "old_server_deleted")
        XCTAssertEqual(notices.first?.level, .info)
    }

    func testMoveServerRespectsAppLock() async {
        let suite = "SyncFlow7Wave5Tests.lock.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(AppLockRules.json(AppLockValue(on: true, afterMinutes: 15)), forKey: AppLockRules.key)
        let lock = AppLockController(defaults: defaults)
        XCTAssertTrue(lock.isLocked)
        XCTAssertFalse(lock.allowsSensitiveUI)

        do {
            _ = try await store.moveSyncServer(
                serverURL: "https://new.example.org",
                inviteToken: nil,
                deleteFromOldServer: true,
                lock: lock
            )
            XCTFail("Expected moveSyncServer to refuse while app is locked")
        } catch {
            XCTAssertEqual(store.syncInfo.server, "https://old.example.org")
        }

        do {
            try await store.deleteOldSyncServer(oldServerURL: "https://old.example.org", lock: lock)
            XCTFail("Expected deleteOldSyncServer to refuse while app is locked")
        } catch {
            // Expected.
        }
    }

    // MARK: Device details with fingerprint (SYN-07)

    func testDeviceDetailsReturnsFingerprintJoinedTransportsAndStatus() async throws {
        locked { backend.syncState.pendingCount = 3 }
        let devices = try backend.devices()
        let me = try XCTUnwrap(devices.first)
        XCTAssertEqual(SyncDeviceDetailsFacts.fingerprintGroups(me.fingerprint).count, 6)
        XCTAssertGreaterThan(me.joinedMs, 0)

        let fetchedDetails = await store.deviceDetails(id: me.id)
        let details = try XCTUnwrap(fetchedDetails)
        XCTAssertEqual(details.id, me.id)
        XCTAssertEqual(details.fingerprint, me.fingerprint)
        XCTAssertEqual(details.joinedMs, me.joinedMs)
        XCTAssertEqual(details.pending, 3)
        XCTAssertTrue(details.isThisDevice)
        XCTAssertTrue(details.online)
        XCTAssertEqual(SyncDeviceDetailsFacts.statusLabel(details), "This iPad")
        XCTAssertFalse(SyncDeviceDetailsFacts.joinedLabel(details.joined).isEmpty)
        XCTAssertEqual(SyncDeviceDetailsFacts.joinedLabel(nil), "Unknown")
        XCTAssertEqual(SyncDeviceDetailsFacts.transportsLabel([.server, .lan]), "Server · Same Wi-Fi")
        XCTAssertEqual(SyncDeviceDetailsFacts.transportsLabel([]), "None")

        let missing = await store.deviceDetails(id: "does-not-exist")
        XCTAssertNil(missing)
    }

    // MARK: Diagnostics › Recent notices

    func testRecentNoticesOrderFormattingAndClear() async throws {
        locked {
            backend.syncState.notices = [
                SyncNoticeInfo(id: 1, timestampMs: 1_700_000_000_000, level: .info, code: "sync_started", message: "Sync started", detail: nil),
                SyncNoticeInfo(id: 2, timestampMs: 1_700_000_060_000, level: .warning, code: "retry_scheduled", message: "Retrying upload", detail: "HTTP 503"),
                SyncNoticeInfo(id: 3, timestampMs: 1_700_000_120_000, level: .error, code: "move_failed", message: "Move failed", detail: "Connection refused"),
            ]
        }

        let notices = await store.syncNotices()
        XCTAssertEqual(notices.map(\.id), [3, 2, 1], "newest notice first")
        XCTAssertEqual(notices[0].level.label, "Error")
        XCTAssertEqual(notices[1].level.label, "Warning")
        XCTAssertEqual(notices[2].level.label, "Info")

        let formatted = SyncNoticeFormatting.plainText(notices)
        XCTAssertTrue(formatted.contains("[ERROR] move_failed: Move failed"))
        XCTAssertTrue(formatted.contains("Connection refused"))

        let logText = DiagnosticLog.text(store.syncInfo, notices: notices)
        XCTAssertTrue(logText.contains("recent notices: 3"))
        XCTAssertTrue(logText.contains("move_failed"))

        try await store.clearSyncNotices()
        let cleared = await store.syncNotices()
        XCTAssertTrue(cleared.isEmpty)
    }

    // MARK: Real Rust-core roundtrip via CoreBridge

    func testRealRustCoreFlow7Roundtrip() async throws {
        XCTAssertTrue(CoreBridge.isLinked, "Expected InksteadCore XCFramework to be linked for Flow 7 roundtrip verification")

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-flow7-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer {
            CoreBridge.forget(path: tempDir.path(percentEncoded: false))
            try? FileManager.default.removeItem(at: tempDir)
        }

        let realBackend = try CoreBridge.openLibrary(path: tempDir.path(percentEncoded: false))
        let realStore = LibraryStore(backend: realBackend)
        await realStore.updateSyncStatus()
        defer {
            try? realBackend.disableSync()
        }

        // Sync off: move and delete fail closed; details and notices are empty.
        XCTAssertThrowsError(try realBackend.moveSyncServer(
            serverURL: "https://sync.example.com", inviteToken: nil, deleteFromOldServer: false
        ))
        XCTAssertThrowsError(try realBackend.deleteOldSyncServer(oldServerURL: "https://sync.example.com"))
        let offDetails = await realStore.deviceDetails(id: "anything")
        XCTAssertNil(offDetails)
        let initialNotices = await realStore.syncNotices()
        XCTAssertTrue(initialNotices.isEmpty)
        XCTAssertThrowsError(try CoreBridge.deviceFingerprint("not-a-valid-key"))

        // Enable LAN-only sync (empty server URL) on the real Rust core.
        _ = try realBackend.enableSync(serverURL: "", deviceName: "Flow 7 iPad", platform: "ipados")
        await realStore.updateSyncStatus()

        let devices = try realBackend.devices()
        XCTAssertEqual(devices.count, 1)
        let me = try XCTUnwrap(devices.first)
        XCTAssertTrue(me.isThisDevice)
        XCTAssertEqual(me.name, "Flow 7 iPad")
        XCTAssertEqual(me.platform, "ipados")
        XCTAssertGreaterThan(me.joinedMs, 0)
        XCTAssertEqual(SyncDeviceDetailsFacts.fingerprintGroups(me.fingerprint).count, 6)
        XCTAssertEqual(try CoreBridge.deviceFingerprint(me.id), me.fingerprint)

        let fetchedRealDetails = await realStore.deviceDetails(id: me.id)
        let details = try XCTUnwrap(fetchedRealDetails)
        XCTAssertEqual(details.id, me.id)
        XCTAssertEqual(details.fingerprint, me.fingerprint)
        XCTAssertEqual(details.joinedMs, me.joinedMs)
        XCTAssertTrue(details.isThisDevice)
        let unknownDetails = await realStore.deviceDetails(id: "unknown-device")
        XCTAssertNil(unknownDetails)

        // Plain HTTP on non-loopback fails closed without changing server.
        do {
            _ = try await realStore.moveSyncServer(
                serverURL: "http://public.example.com", inviteToken: nil, deleteFromOldServer: false
            )
            XCTFail("Expected non-loopback HTTP server URL to be rejected")
        } catch {
            XCTAssertNil(realStore.syncInfo.server)
        }

        // Unreachable loopback server fails closed and records a real SyncNotice in core.
        do {
            _ = try await realStore.moveSyncServer(
                serverURL: "http://127.0.0.1:1", inviteToken: nil, deleteFromOldServer: false
            )
            XCTFail("Expected unreachable loopback server move to fail")
        } catch {
            XCTAssertNil(realStore.syncInfo.server)
        }

        let notices = await realStore.syncNotices()
        XCTAssertFalse(notices.isEmpty)
        XCTAssertEqual(notices[0].code, "move_failed")
        XCTAssertEqual(notices[0].level, .error)

        // Clearing notices removes them in the real Rust core.
        try await realStore.clearSyncNotices()
        let afterClear = await realStore.syncNotices()
        XCTAssertTrue(afterClear.isEmpty)
    }
}
