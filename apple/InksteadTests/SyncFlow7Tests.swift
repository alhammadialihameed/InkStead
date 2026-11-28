// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Flow 7 (sync): the first run's "Choose how to sync", the popover's rows,
/// the status card's words, the pairing countdown and "Tell me when sync
/// stops".
@MainActor
final class SyncFlow7Tests: XCTestCase {
    // These compare English strings; the in-app language is a synced setting that an Arabic UI run can leave behind.
    private var languageBefore = AppLanguage.system

    override func setUp() async throws {
        try await super.setUp()
        languageBefore = AppSettings.shared.language
        AppSettings.shared.setLanguage(.en)
    }

    override func tearDown() async throws {
        AppSettings.shared.setLanguage(languageBefore)
        try await super.tearDown()
    }

    // MARK: Choose how to sync

    func testWithoutAProviderTheChoiceStartsOnTheSameWiFi() {
        let choice = SyncChoice(configured: [])
        XCTAssertEqual(choice.way, .lan)
        XCTAssertFalse(choice.isAvailable(.cloud))
        XCTAssertEqual(choice.reason(.cloud), "Not configured in this build")
        XCTAssertEqual(choice.buttonTitle, "Use same Wi-Fi only")
        XCTAssertEqual(choice.page, .syncLan)
    }

    func testWithAProviderTheChoiceStartsOnTheOwnCloud() {
        let choice = SyncChoice(configured: [.dropbox, .iCloud])
        XCTAssertEqual(choice.way, .cloud)
        // The prototype's order: Google Drive, OneDrive, Dropbox, then iCloud.
        XCTAssertEqual(choice.cloud, .dropbox)
        XCTAssertEqual(choice.buttonTitle, "Continue with Dropbox")
        XCTAssertEqual(choice.page, .syncCloud(.dropbox))
    }

    func testADimmedWayOrProviderCannotBePicked() {
        var choice = SyncChoice(configured: [.googleDrive])
        choice.pick(.inkstead)
        XCTAssertEqual(choice.way, .cloud, "Inkstead Sync is not available yet")
        choice.pick(.oneDrive)
        XCTAssertEqual(choice.cloud, .googleDrive, "OneDrive has no client id in this build")
        XCTAssertEqual(choice.reason(.inkstead), "Not available yet")
        XCTAssertNil(choice.reason(.server))
    }

    func testTheButtonNamesTheChoice() {
        var choice = SyncChoice(configured: [.googleDrive])
        XCTAssertEqual(choice.buttonTitle, "Continue with Google Drive")
        choice.pick(.server)
        XCTAssertEqual(choice.buttonTitle, "Connect a server")
        XCTAssertEqual(choice.page, .syncServer)
        choice.pick(.googleDrive)
        XCTAssertEqual(choice.way, .cloud, "picking a provider picks the own cloud")
    }

    func testTheSetupPagesOpenInSyncAndDevices() {
        for page in [SettingsPage.syncServer, .syncLan, .syncCloud(.dropbox)] {
            XCTAssertEqual(page.place.group, .sync)
            XCTAssertEqual(page.place.push, page)
        }
    }

    // MARK: Popover and status card

    private func info(phase: SyncPhase = .online, pending: Int = 0, devices: Int = 3, transports: [SyncTransport]) -> SyncInfo {
        SyncInfo(phase: phase, server: transports.contains(.server) ? "https://sync.example.nl" : nil, pending: pending,
                 lastSyncedMs: Int64(Date().timeIntervalSince1970 * 1000), deviceCount: devices, message: nil,
                 transports: transports)
    }

    func testThePopoverShowsOnlyTheRowsTheAppKnows() {
        let rows = SyncFacts.rows(info(transports: [.googleDrive]))
        XCTAssertEqual(rows.map(\.title), ["Sync", "Connection", "Waiting to send"], "no Storage: the core does not report it")
        XCTAssertEqual(rows[0].value, "Own cloud · Google Drive")
        XCTAssertEqual(rows[2].value, "Nothing")
        XCTAssertEqual(SyncFacts.rows(info(pending: 4, transports: [.lan]))[2].value, "4 changes")
    }

    func testTheSyncRowNamesTheWay() {
        XCTAssertEqual(SyncFacts.method(info(transports: [.server, .lan])), "Own server")
        XCTAssertEqual(SyncFacts.method(info(transports: [.lan])), "Same Wi-Fi only")
    }

    func testTheStatusCardSaysTheDevicesAreInStep() {
        XCTAssertEqual(SyncFacts.headline(info(devices: 4, transports: [.lan])), "Your 4 devices are in step")
        XCTAssertEqual(SyncFacts.headline(info(pending: 2, devices: 4, transports: [.lan])), "Sending 2 changes")
        XCTAssertEqual(SyncFacts.encryptedLine(info(transports: [.server])), "sync.example.nl · end-to-end encrypted")
        XCTAssertEqual(SyncFacts.summary(info(transports: [.lan])), "Everything sent and received, just now")
    }

    func testDevicesListThisDeviceFirstThenByLastSeen() {
        let now = Date()
        let ms = { (minutes: Double) in Int64((now.timeIntervalSince1970 - minutes * 60) * 1000) }
        let list = [
            SyncDevice(id: "a", name: "Pixel 9", platform: "android", lastSeenMs: ms(60 * 24 * 3), isThisDevice: false),
            SyncDevice(id: "b", name: "iPad Air", platform: "ipados", lastSeenMs: ms(0), isThisDevice: true),
            SyncDevice(id: "c", name: "Galaxy Tab", platform: "android", lastSeenMs: ms(2), isThisDevice: false),
        ]
        let ordered = SyncDevice.ordered(list)
        XCTAssertEqual(ordered.map(\.id), ["b", "c", "a"])
        XCTAssertTrue(ordered[1].isRecent(now: now), "seen two minutes ago: the green dot")
        XCTAssertFalse(ordered[2].isRecent(now: now))
        XCTAssertEqual(ordered[0].detail, "iPadOS · This iPad")
    }

    // MARK: Countdown

    func testTheRingCountsDownTheFiveMinutes() {
        XCTAssertEqual(PairingCountdown.label(252), "4:12")
        XCTAssertEqual(PairingCountdown.label(0.2), "0:01")
        XCTAssertEqual(PairingCountdown.label(-3), "0:00")
        XCTAssertEqual(PairingCountdown.fraction(left: 300), 1)
        XCTAssertEqual(PairingCountdown.fraction(left: 150), 0.5, accuracy: 0.001)
        XCTAssertEqual(PairingCountdown.fraction(left: -1), 0)
    }

    // MARK: Tell me when sync stops

    func testTheNotificationComesADayAfterTheLastSyncWhileChangesWait() {
        let now = Date()
        var waiting = info(phase: .offline, pending: 3, transports: [.lan])
        waiting.lastSyncedMs = Int64((now.timeIntervalSince1970 - 3600) * 1000)
        let date = SyncStopAlert.fireDate(for: waiting, enabled: true, now: now)
        XCTAssertNotNil(date)
        XCTAssertEqual(date!.timeIntervalSince(now), 23 * 3600, accuracy: 1)

        XCTAssertNil(SyncStopAlert.fireDate(for: waiting, enabled: false, now: now), "off: no notification")
        XCTAssertNil(SyncStopAlert.fireDate(for: info(transports: [.lan]), enabled: true, now: now), "nothing waits")
        XCTAssertNil(SyncStopAlert.fireDate(for: .off, enabled: true, now: now))

        waiting.lastSyncedMs = Int64((now.timeIntervalSince1970 - 3 * 86400) * 1000)
        let late = SyncStopAlert.fireDate(for: waiting, enabled: true, now: now)!
        XCTAssertEqual(late.timeIntervalSince(now), 60, accuracy: 1, "a day already gone: a minute from now")
    }
}
