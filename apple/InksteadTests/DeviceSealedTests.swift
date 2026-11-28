// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// SYN-03 and spec 08 (privacy point 6): what belongs to this device stays on it. The device id lives beside the
/// device keys in a folder left out of backups; an id an earlier version kept in the preferences is taken only on the
/// same device, never on a device a backup was restored to.
final class DeviceSealedTests: XCTestCase {
    func testTheIdBesideTheKeysWins() {
        let id = SyncIdentity.resolveDeviceID(file: "d-file", preferences: "d-prefs", hasLocalState: true) { "d-new" }
        XCTAssertEqual(id.id, "d-file")
        XCTAssertFalse(id.write)
    }

    func testAnUpgradeOnTheSameDeviceKeepsItsId() {
        let id = SyncIdentity.resolveDeviceID(file: nil, preferences: "d-prefs", hasLocalState: true) { "d-new" }
        XCTAssertEqual(id.id, "d-prefs")
        XCTAssertTrue(id.write, "the id is not moved beside the keys")
    }

    func testARestoreOntoANewDeviceGetsItsOwnId() {
        // The preferences came back from the backup; the keys and caches did not.
        let id = SyncIdentity.resolveDeviceID(file: nil, preferences: "d-old-device", hasLocalState: false) { "d-new" }
        XCTAssertEqual(id.id, "d-new", "a restored device writes as the old one")
        XCTAssertTrue(id.write)
    }

    func testAFirstLaunchMakesOne() {
        let id = SyncIdentity.resolveDeviceID(file: nil, preferences: nil, hasLocalState: false) { "d-new" }
        XCTAssertEqual(id.id, "d-new")
    }

    func testTheKeysFolderIsLeftOutOfBackups() throws {
        let url = SyncIdentity.appDataURL
        XCTAssertEqual(try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }

    func testTheDeviceIdIsNoLongerInThePreferences() {
        _ = SyncIdentity.deviceID
        XCTAssertNil(UserDefaults.standard.string(forKey: "sync.deviceId"))
        let file = SyncIdentity.appDataURL.appendingPathComponent(SyncIdentity.deviceIDFile)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "the id is not kept beside the keys")
    }
}
