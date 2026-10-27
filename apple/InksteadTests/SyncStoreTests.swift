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
