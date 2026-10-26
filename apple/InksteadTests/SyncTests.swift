// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Sync helpers that need no server: remote text edits keeping the cursor,
/// status mapping, codes, synced settings, and the stub's fake sync.
final class SyncTests: XCTestCase {
    // MARK: Remote edits

    func testInsertBeforeCursorShiftsIt() {
        let result = RemoteEdits.apply(
            [RemoteTextEdit(start: 0, length: 0, text: "Hello ")],
            to: "world", selection: NSRange(location: 3, length: 0)
        )
        XCTAssertEqual(result.text, "Hello world")
        XCTAssertEqual(result.selection, NSRange(location: 9, length: 0))
    }

    func testInsertAfterCursorLeavesIt() {
        let result = RemoteEdits.apply(
            [RemoteTextEdit(start: 5, length: 0, text: "!")],
            to: "Hello", selection: NSRange(location: 2, length: 0)
        )
        XCTAssertEqual(result.text, "Hello!")
        XCTAssertEqual(result.selection, NSRange(location: 2, length: 0))
    }

    func testInsertAtCursorLandsAfterIt() {
        let result = RemoteEdits.apply(
            [RemoteTextEdit(start: 2, length: 0, text: "XX")],
            to: "abcd", selection: NSRange(location: 2, length: 0)
        )
        XCTAssertEqual(result.text, "abXXcd")
        XCTAssertEqual(result.selection.location, 2)
    }

    func testDeleteAroundSelectionKeepsItInside() {
        // "one two three", selection on "two"; another device deletes "ne tw".
        let result = RemoteEdits.apply(
            [RemoteTextEdit(start: 1, length: 5, text: "")],
            to: "one two three", selection: NSRange(location: 4, length: 3)
        )
        XCTAssertEqual(result.text, "oo three")
        XCTAssertEqual(result.selection, NSRange(location: 1, length: 1))
    }

    func testEditsApplyInOrderWithUTF16Offsets() {
        // The emoji is two UTF-16 units; the cursor sits between it and "b".
        let result = RemoteEdits.apply(
            [RemoteTextEdit(start: 3, length: 0, text: "a"), RemoteTextEdit(start: 0, length: 2, text: "")],
            to: "😀b", selection: NSRange(location: 2, length: 0)
        )
        XCTAssertEqual(result.text, "ba")
        XCTAssertEqual(result.selection, NSRange(location: 0, length: 0))
    }

    func testOutOfRangeEditIsClamped() {
        let result = RemoteEdits.apply(
            [RemoteTextEdit(start: 99, length: 5, text: "!")],
            to: "abc", selection: NSRange(location: 1, length: 0)
        )
        XCTAssertEqual(result.text, "abc!")
        XCTAssertEqual(result.selection.location, 1)
    }

    // MARK: Status

    func testHealthFromStatus() {
        var info = SyncInfo.off
        XCTAssertEqual(info.health, .off)
        info.phase = .online
        XCTAssertEqual(info.health, .upToDate)
        info.pending = 3
        XCTAssertEqual(info.health, .sending(3))
        info.phase = .offline
        XCTAssertEqual(info.health, .offline(3))
        info.phase = .error
        info.message = "Quota full"
        XCTAssertEqual(info.health, .attention("Quota full"))
    }

    func testServerHost() {
        var info = SyncInfo.off
        info.server = "https://sync.example.nl:8443"
        XCTAssertEqual(info.serverHost, "sync.example.nl")
    }

    // MARK: Codes and addresses

    func testServerURLGetsScheme() {
        XCTAssertEqual(SyncCodes.serverURL(" sync.example.org/ "), "https://sync.example.org")
        XCTAssertEqual(SyncCodes.serverURL("http://192.168.1.4:8080"), "http://192.168.1.4:8080")
        XCTAssertTrue(SyncCodes.isValidServerURL("https://sync.example.org"))
        XCTAssertFalse(SyncCodes.isValidServerURL("ftp://sync.example.org"))
        XCTAssertFalse(SyncCodes.isValidServerURL(""))
    }

    func testPairingPayload() {
        let payload = "inkstead://pair?v=1&s=https://sync.example.org&p=abc&k=def&f=ghi"
        XCTAssertTrue(SyncCodes.isPairingPayload(payload))
        XCTAssertEqual(SyncCodes.server(inPairingPayload: payload), "https://sync.example.org")
        XCTAssertNil(SyncCodes.server(inPairingPayload: "inkstead://pair?v=1&s=lan&p=a"))
        XCTAssertFalse(SyncCodes.isPairingPayload("https://example.org"))
    }

    func testTypedCodeCleaning() {
        XCTAssertEqual(SyncCodes.cleaned("  ABCD-EFGH \n IJKL  "), "ABCD-EFGH IJKL")
        XCTAssertFalse(SyncCodes.looksComplete("ABCD-EFGH"))
        XCTAssertTrue(SyncCodes.looksComplete("ABCD-EFGH-JKMN-PQRS"))
    }

    func testCountdown() {
        XCTAssertEqual(AddDeviceView.countdown(252), "4:12")
        XCTAssertEqual(AddDeviceView.countdown(0.2), "0:01")
    }

    // MARK: Synced settings

    func testSyncedSettingJSON() {
        XCTAssertEqual(SyncedSetting.encode("dark"), "\"dark\"")
        XCTAssertEqual(SyncedSetting.string("\"ar\""), "ar")
        XCTAssertEqual(SyncedSetting.string("nl"), "nl")
        XCTAssertNil(SyncedSetting.string(nil))
        XCTAssertEqual(SyncedSetting.bool("true"), true)
        XCTAssertNil(SyncedSetting.bool("\"yes\""))
    }

    func testSettingsFollowTheLibrary() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "sync-tests-\(UUID().uuidString)"))
        let settings = AppSettings(defaults: defaults)
        let library = StubLibraryBackend()
        try library.setSetting(SyncedSetting.theme, value: SyncedSetting.encode("dark"))
        settings.attach(library)
        XCTAssertEqual(settings.theme, .dark)
        // Missing values are filled in from this device.
        XCTAssertEqual(SyncedSetting.bool(library.setting(SyncedSetting.darkPages)), settings.darkPages)

        settings.setDarkPages(true)
        XCTAssertEqual(library.setting(SyncedSetting.darkPages), "true")

        try library.setSetting(SyncedSetting.theme, value: SyncedSetting.encode("light"))
        settings.pullSynced()
        XCTAssertEqual(settings.theme, .light)
        settings.detach()
    }

    // MARK: Stub sync

    func testStubSyncLifecycle() throws {
        let library = StubLibraryBackend()
        let events = EventLog()
        let subscription = library.events.subscribe { events.append($0) }
        XCTAssertEqual(library.syncStatus().phase, .off)
        XCTAssertThrowsError(try library.pairingOffer())

        let status = try library.enableSync(serverURL: "https://sync.example.org", deviceName: "Test iPad", platform: "ipados")
        XCTAssertEqual(status.phase, .online)
        XCTAssertEqual(status.deviceCount, 1)
        XCTAssertEqual(try library.recoveryCode().split(separator: "-").count, 12)

        let offer = try library.pairingOffer()
        XCTAssertTrue(SyncCodes.isPairingPayload(offer.qrPayload))
        XCTAssertEqual(SyncCodes.server(inPairingPayload: offer.qrPayload), "https://sync.example.org")
        XCTAssertEqual(offer.code.split(separator: "-").count, 8)
        XCTAssertGreaterThan(offer.expires, Date())

        let devices = try library.devices()
        XCTAssertEqual(devices.count, 1)
        XCTAssertTrue(devices[0].isThisDevice)
        XCTAssertThrowsError(try library.revokeDevice(id: devices[0].id))

        library.setOnline(false)
        XCTAssertEqual(library.syncStatus().phase, .offline)
        library.setOnline(true)
        XCTAssertNil(library.handoff())

        try library.disableSync()
        XCTAssertEqual(library.syncStatus(), .off)

        XCTAssertTrue(events.all.contains(LibraryEvent(kind: .status, path: nil)))
        _ = subscription
    }

    // MARK: Pairing confirmation (SYN-06)

    func testConfirmCodeFormatting() {
        XCTAssertEqual(SyncCodes.formattedConfirmCode("123456"), "123 456")
        XCTAssertEqual(SyncCodes.formattedConfirmCode(" 123 456 "), "123 456")
        XCTAssertEqual(SyncCodes.formattedConfirmCode("12345"), "12345")
    }

    func testDefaultDeviceName() {
        XCTAssertEqual(SyncIdentity.defaultDeviceName(name: "Ali's iPad", model: "iPad", simulatorName: nil), "Ali's iPad")
        XCTAssertEqual(
            SyncIdentity.defaultDeviceName(name: "iPad", model: "iPad", simulatorName: "iPad Pro 13-inch (M4)"),
            "iPad Pro 13-inch (M4)"
        )
        let generic = SyncIdentity.defaultDeviceName(name: "iPhone", model: "iPhone", simulatorName: nil)
        XCTAssertNotEqual(generic, "iPhone")
        XCTAssertTrue(generic.contains("iPhone"))
    }

    func testStubPairingRequestIsAdded() throws {
        let library = try syncingStub()
        let offer = try library.pairingOffer()
        XCTAssertTrue(SyncCodes.isPairingPayload(offer.qrPayload))
        XCTAssertNil(library.pairingRequest())

        let request = try waitForRequest(library)
        XCTAssertEqual(request.confirmCode.count, 6)
        XCTAssertTrue(request.confirmCode.allSatisfy(\.isNumber))

        try library.answerPairing(accept: true)
        XCTAssertNil(library.pairingRequest())
        let devices = try library.devices()
        XCTAssertEqual(devices.count, 2)
        XCTAssertTrue(devices.contains { $0.name == request.deviceName && !$0.isThisDevice })
        XCTAssertEqual(library.syncStatus().deviceCount, 2)
        // Answered once; nobody is waiting any more.
        XCTAssertThrowsError(try library.answerPairing(accept: true))
    }

    func testStubPairingRequestIsTurnedAway() throws {
        let library = try syncingStub()
        _ = try library.pairingOffer()
        _ = try waitForRequest(library)
        try library.answerPairing(accept: false)
        XCTAssertNil(library.pairingRequest())
        XCTAssertEqual(try library.devices().count, 1)
    }

    func testNewOfferDropsTheWaitingDevice() throws {
        let library = try syncingStub()
        _ = try library.pairingOffer()
        _ = try waitForRequest(library)
        locked { library.syncState.requestDelay = nil }
        _ = try library.pairingOffer()
        XCTAssertNil(library.pairingRequest())
    }

    func testStubJoinFinishes() throws {
        let library = StubLibraryBackend()
        let join = StubPendingJoin(
            library: library, serverURL: "https://sync.example.org", deviceName: "New iPad", platform: "ipados", delay: 0.05
        )
        XCTAssertEqual(join.confirmCode.count, 6)
        let backend = try join.finish()
        XCTAssertTrue(backend === library)
        XCTAssertEqual(library.syncStatus().phase, .online)
        XCTAssertEqual(try library.devices().first?.name, "New iPad")
    }

    func testStubJoinCancelStopsTheWait() {
        let library = StubLibraryBackend()
        let join = StubPendingJoin(
            library: library, serverURL: "https://sync.example.org", deviceName: "New iPad", platform: "ipados", delay: 60
        )
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.05) { join.cancel() }
        let started = Date()
        XCTAssertThrowsError(try join.finish())
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
        XCTAssertEqual(library.syncStatus().phase, .off)
    }

    /// A stub library with sync on whose offers are answered at once.
    private func syncingStub() throws -> StubLibraryBackend {
        let library = StubLibraryBackend()
        locked { library.syncState.requestDelay = 0.01 }
        _ = try library.enableSync(serverURL: "https://sync.example.org", deviceName: "Test iPad", platform: "ipados")
        return library
    }

    private func waitForRequest(_ library: StubLibraryBackend) throws -> PairingRequestInfo {
        let arrived = expectation(description: "a device answers")
        arrived.assertForOverFulfill = false
        let subscription = library.events.subscribe { event in
            if event.kind == .status, library.pairingRequest() != nil { arrived.fulfill() }
        }
        if library.pairingRequest() != nil { arrived.fulfill() }
        wait(for: [arrived], timeout: 5)
        _ = subscription
        return try XCTUnwrap(library.pairingRequest())
    }

    func testSubscriptionEndsWhenReleased() {
        let hub = LibraryEventHub()
        let events = EventLog()
        var subscription: LibraryEventSubscription? = hub.subscribe { events.append($0) }
        hub.post(LibraryEvent(kind: .tree, path: nil))
        subscription = nil
        hub.post(LibraryEvent(kind: .tree, path: nil))
        XCTAssertEqual(events.all.count, 1)
        XCTAssertNil(subscription)
    }

    func testRemoteDocumentConcerns() {
        XCTAssertTrue(RemoteDocumentChange(path: nil).concerns("a.md"))
        XCTAssertTrue(RemoteDocumentChange(path: "Notes/a.md").concerns("Notes/a.md"))
        XCTAssertTrue(RemoteDocumentChange(path: "Book.ink/pages/p-1").concerns("Book.ink"))
        XCTAssertFalse(RemoteDocumentChange(path: "Notes/b.md").concerns("Notes/a.md"))
    }

    func testDiagnosticLogHasNoNames() {
        var info = SyncInfo.off
        info.phase = .online
        info.server = "https://private-name.example.org"
        let text = DiagnosticLog.text(info)
        XCTAssertFalse(text.contains("private-name"))
        XCTAssertTrue(text.contains("state: online"))
    }
}

/// Collects events from any thread.
private final class EventLog: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [LibraryEvent] = []

    func append(_ event: LibraryEvent) {
        lock.lock()
        events.append(event)
        lock.unlock()
    }

    var all: [LibraryEvent] {
        lock.lock()
        defer { lock.unlock() }
        return events
    }
}

#if canImport(InksteadCore)
import InksteadCore

/// Errors from the core show their detail, not the Swift value dump.
final class ErrorTextTests: XCTestCase {
    func testSyncErrorShowsTheSentenceOnly() {
        let error = InksteadError.Sync(detail: "sync: This code is no longer valid. Show a new code on your other device.")
        XCTAssertEqual(error.userMessage, "This code is no longer valid. Show a new code on your other device.")
    }

    func testOtherCoreErrorsShowTheirDetail() {
        XCTAssertEqual(InksteadError.NotFound(detail: "not found: notes/a.md").userMessage, "not found: notes/a.md")
    }
}
#endif
