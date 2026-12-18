// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The store's sync state: status reads stay off the main thread (a slow
/// core never blocks opening Sync and devices), and "Continue where you left
/// off" goes away with sync.
@MainActor
final class SyncStoreTests: XCTestCase {
    private var backend: StubLibraryBackend!
    private var store: LibraryStore!

    override func setUp() async throws {
        backend = StubLibraryBackend()
        _ = try backend.enableSync(serverURL: "https://sync.example.org", deviceName: "Test iPad", platform: "ipados")
        store = LibraryStore(backend: backend)
    }

    override func tearDown() async throws {
        store = nil
        backend = nil
    }

    private func handoff(minutesAgo: Double = 1) -> HandoffInfo {
        HandoffInfo(
            path: "Physics.ink", pageID: nil, deviceName: "Phone",
            atMs: Int64((Date().timeIntervalSince1970 - minutesAgo * 60) * 1000)
        )
    }

    // MARK: Status off the main thread (item 2)

    private func waitForStatusRead() async throws {
        let deadline = ContinuousClock.now + .seconds(2)
        while !store.isReadingSyncStatus {
            guard ContinuousClock.now < deadline else { throw CancellationError() }
            await Task.yield()
        }
    }

    func testRestartStartsDownloadsOnlyInsideTheCurrentContainer() async throws {
        _ = try backend.enableFolderSync(.iCloud, folder: "/old/Sync")
        let folder = URL(fileURLWithPath: "/new container/Sync", isDirectory: true)
        let query = RecordingMetadataQuery()
        defer { store.stopCloudFolder() }
        await store.startICloudSync(resolve: { folder }, query: query)
        XCTAssertTrue(query.didStart)
        XCTAssertTrue(query.predicate?.evaluate(with: [NSMetadataItemPathKey: "/new container/Sync/item"]) == true)
        XCTAssertFalse(query.predicate?.evaluate(with: [NSMetadataItemPathKey: "/new container/Sync-old/item"]) == true)
        XCTAssertFalse(query.predicate?.evaluate(with: [NSMetadataItemPathKey: "/old/Sync/item"]) == true)
    }

    func testFailedDownloadQueryCanBeRetried() async throws {
        _ = try backend.enableFolderSync(.iCloud, folder: "/old/Sync")
        let folder = URL(fileURLWithPath: "/new/Sync", isDirectory: true)
        let query = RecordingMetadataQuery()
        query.allowsStart = false
        defer { store.stopCloudFolder() }
        await store.startICloudSync(resolve: { folder }, query: query)
        XCTAssertNil(store.iCloudDownloader)
        query.allowsStart = true
        await store.startICloudSync(resolve: { folder }, query: query)
        XCTAssertEqual(store.iCloudDownloader?.folder, folder)
    }

    func testICloudRestartWaitsForTheStatusAlreadyBeingRead() async throws {
        _ = try backend.enableFolderSync(.iCloud, folder: "/synthetic")
        store.syncInfo = .off
        locked { backend.syncState.statusDelay = 0.1 }
        let read = Task { await store.updateSyncStatus() }
        try await waitForStatusRead()
        let restart = await store.iCloudBackendForRestart()
        XCTAssertTrue(restart === backend)
        await read.value
    }

    func testICloudRestartRejectsAnOldEnabledSnapshot() async throws {
        store.syncInfo = try backend.enableFolderSync(.iCloud, folder: "/synthetic")
        try backend.disableSync()
        let restart = await store.iCloudBackendForRestart()
        XCTAssertNil(restart)
    }

    func testICloudRestartDoesNotReconnectAfterClose() async throws {
        _ = try backend.enableFolderSync(.iCloud, folder: "/synthetic")
        locked { backend.syncState.statusDelay = 0.1 }
        let restart = Task { await store.iCloudBackendForRestart() }
        try await waitForStatusRead()
        store.closeLibrary()
        let result = await restart.value
        XCTAssertNil(result)
    }

    func testICloudRestartDoesNotReconnectAfterDisconnect() async throws {
        _ = try backend.enableFolderSync(.iCloud, folder: "/synthetic")
        locked { backend.syncState.statusDelay = 0.1 }
        let restart = Task { await store.iCloudBackendForRestart() }
        try await waitForStatusRead()
        store.disconnectCloud(.iCloud)
        let result = await restart.value
        XCTAssertNil(result)
        await store.updateSyncStatus()
        XCTAssertFalse(store.syncInfo.clouds.contains(.iCloud))
    }

    /// After a launch the iCloud link is set up but not connected yet: the restart that tells the core where the
    /// container is now still runs. It used to wait for the next time the app came to the front.
    func testICloudRestartRunsBeforeTheCloudAnswers() async throws {
        _ = try backend.enableFolderSync(.iCloud, folder: "/synthetic")
        backend.pauseSync()
        await store.updateSyncStatus()
        XCTAssertFalse(store.syncInfo.transports.contains(.iCloud))
        XCTAssertTrue(store.syncInfo.clouds.contains(.iCloud))
        let restart = await store.iCloudBackendForRestart()
        XCTAssertTrue(restart === backend)
    }

    func testSafeModeDoesNotRestartICloud() async throws {
        _ = try backend.enableFolderSync(.iCloud, folder: "/synthetic")
        let old = SafeMode.active
        defer { SafeMode.active = old }
        SafeMode.active = true
        let result = await store.iCloudBackendForRestart()
        XCTAssertNil(result)
    }

    func testRefreshingTheStatusReturnsAtOnceWhenTheCoreIsSlow() async {
        locked {
            backend.syncState.statusDelay = 0.8
            // enableSync in setUp read the status itself.
            backend.syncState.statusReadsOnMainThread = 0
        }
        let start = ContinuousClock.now
        store.refreshSyncStatus()
        let elapsed = ContinuousClock.now - start
        XCTAssertLessThan(elapsed, .milliseconds(100), "the main thread waited for the core")

        await store.updateSyncStatus()
        XCTAssertTrue(store.syncInfo.isEnabled)
        XCTAssertEqual(locked { backend.syncState.statusReadsOnMainThread }, 0)
    }

    func testStatusEventsDuringAReadCauseOneMoreRead() async {
        locked { backend.syncState.statusDelay = 0.2 }
        async let first: Void = store.updateSyncStatus()
        // Let the first read start, then ask twice more while it runs.
        try? await Task.sleep(for: .milliseconds(50))
        store.refreshSyncStatus()
        store.refreshSyncStatus()
        await first
        XCTAssertFalse(store.isReadingSyncStatus)
        XCTAssertFalse(store.syncStatusIsStale)
        XCTAssertTrue(store.syncInfo.isEnabled)
    }

    func testAStatusFromAClosedLibraryIsDropped() async {
        locked { backend.syncState.statusDelay = 0.2 }
        async let read: Void = store.updateSyncStatus()
        try? await Task.sleep(for: .milliseconds(50))
        store.closeLibrary()
        await read
        XCTAssertEqual(store.syncInfo, .off)
    }

    // MARK: Continue where you left off (item 6)

    func testHandoffShowsWhileSyncIsOn() async {
        await store.updateSyncStatus()
        store.applyHandoff(handoff())
        XCTAssertNotNil(store.handoff)
    }

    func testHandoffNeverShowsWithSyncOff() {
        store.syncInfo = .off
        store.applyHandoff(handoff())
        XCTAssertNil(store.handoff)
    }

    func testTurningSyncOffRemovesTheBannerAtOnce() async {
        await store.updateSyncStatus()
        store.applyHandoff(handoff())
        XCTAssertNotNil(store.handoff)

        store.disableSync()
        XCTAssertNil(store.handoff, "the banner stayed after Turn off sync")

        // And it stays away once the core has turned sync off, even though
        // the stub still remembers the other device's position.
        locked { backend.syncState.otherDevicePosition = handoff() }
        try? await Task.sleep(for: .milliseconds(200))
        await store.updateSyncStatus()
        store.refreshHandoff()
        try? await Task.sleep(for: .milliseconds(200))
        XCTAssertFalse(store.syncInfo.isEnabled)
        XCTAssertNil(store.handoff)
    }

    func testSyncTurnedOffElsewhereClearsTheBanner() async throws {
        await store.updateSyncStatus()
        store.applyHandoff(handoff())
        try backendDisable()
        await store.updateSyncStatus()
        XCTAssertNil(store.handoff)
    }

    func testAnOldPositionIsNotOffered() async {
        await store.updateSyncStatus()
        store.applyHandoff(handoff(minutesAgo: 25 * 60))
        XCTAssertNil(store.handoff)
    }

    private func backendDisable() throws {
        try backend.disableSync()
    }
}

/// Exercise the downloader setup without querying a signed-in iCloud account.
private final class RecordingMetadataQuery: NSMetadataQuery {
    var allowsStart = true
    private(set) var didStart = false
    override func start() -> Bool {
        didStart = allowsStart
        return allowsStart
    }
    override func stop() {}
}
