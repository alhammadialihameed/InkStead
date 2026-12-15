// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Adding a device and seeing it (Ali's beta: "iCloud sync works, but I can't add another device or see whether it
/// was added"). Without a server the core offers the code over the local network only, so a library that syncs only
/// through a cloud folder adds a device through that folder; Devices says when this one is still alone.
@MainActor
final class SyncDevicesTests: XCTestCase {
    func testICloudAloneAddsThroughICloud() {
        XCTAssertEqual(AddDeviceWay.way(for: [.iCloud]), .cloud(.iCloud))
    }

    func testAnotherCloudAloneAddsThroughThatCloud() {
        XCTAssertEqual(AddDeviceWay.way(for: [.dropbox]), .cloud(.dropbox))
        // iCloud first where there are several: no sign-in on an Apple device.
        XCTAssertEqual(AddDeviceWay.way(for: [.googleDrive, .iCloud]), .cloud(.iCloud))
    }

    func testAServerOrTheSameWiFiShowsTheCode() {
        XCTAssertEqual(AddDeviceWay.way(for: [.server]), .code)
        XCTAssertEqual(AddDeviceWay.way(for: [.lan]), .code)
        XCTAssertEqual(AddDeviceWay.way(for: [.iCloud, .lan]), .code)
        XCTAssertEqual(AddDeviceWay.way(for: [.server, .iCloud]), .code)
        XCTAssertEqual(AddDeviceWay.way(for: []), .code)
    }

    func testDevicesSaysWhenThisDeviceIsAlone() {
        TestLanguage.pinEnglish(for: self)
        let iPad = SyncDevice(id: "a", name: "My iPad", platform: "ipados", lastSeenMs: 0, isThisDevice: true)
        let iPhone = SyncDevice(id: "b", name: "My iPhone", platform: "ios", lastSeenMs: 0, isThisDevice: true)
        XCTAssertEqual(SyncDeviceWords.onlyThisDevice([iPad]), "Only this iPad so far. Add a device to sync with your iPhone or Mac.")
        XCTAssertEqual(SyncDeviceWords.onlyThisDevice([iPhone]), "Only this iPhone so far. Add a device to sync with your iPad or Mac.")
    }

    func testDevicesSaysNothingOnceAnotherJoinedOrWhileLoading() {
        let this = SyncDevice(id: "a", name: "My iPad", platform: "ipados", lastSeenMs: 0, isThisDevice: true)
        let other = SyncDevice(id: "b", name: "Lab iPhone", platform: "ios", lastSeenMs: 1, isThisDevice: false)
        XCTAssertNil(SyncDeviceWords.onlyThisDevice([this, other]))
        XCTAssertNil(SyncDeviceWords.onlyThisDevice([]))
    }
}
