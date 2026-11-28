// SPDX-License-Identifier: GPL-3.0-or-later

import Security
import XCTest
@testable import Inkstead

/// ADR 0002: the device's sync keys in the Keychain, on this device only. The move from the files, its idempotency,
/// a refusing keystore, a reset one (SecretsMissing) and a restore are the core's tests (sync/config.rs); these check
/// the Apple store under them.
final class DeviceKeychainTests: XCTestCase {
    private var name = ""

    override func setUp() {
        name = "test/\(UUID().uuidString)"
    }

    override func tearDown() {
        DeviceKeychain.remove(name)
    }

    func testAnItemRoundTripsAndGoes() {
        XCTAssertNil(DeviceKeychain.get(name))
        XCTAssertTrue(DeviceKeychain.set(name, Data([1, 2, 3])))
        XCTAssertEqual(DeviceKeychain.get(name), Data([1, 2, 3]))
        XCTAssertTrue(DeviceKeychain.set(name, Data([4])), "replacing failed")
        XCTAssertEqual(DeviceKeychain.get(name), Data([4]))
        DeviceKeychain.remove(name)
        XCTAssertNil(DeviceKeychain.get(name))
    }

    func testALockedKeychainIsNotLostKeys() {
        XCTAssertEqual(DeviceKeychain.read(name), .notFound)
        XCTAssertEqual(DeviceKeychain.read(status: errSecItemNotFound, data: nil), .notFound)
        XCTAssertEqual(DeviceKeychain.read(status: errSecInteractionNotAllowed, data: nil), .unavailable,
                       "before the first unlock the keys would be taken for lost")
        XCTAssertEqual(DeviceKeychain.read(status: errSecSuccess, data: Data([1])), .found(Data([1])))
        XCTAssertTrue(DeviceKeychain.set(name, Data([2])))
        XCTAssertEqual(DeviceKeychain.read(name), .found(Data([2])))
    }

    func testItemsStayOnThisDevice() {
        XCTAssertTrue(DeviceKeychain.set(name, Data([9])))
        XCTAssertEqual(DeviceKeychain.accessibility(name), kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String,
                       "not a ThisDeviceOnly item: a backup could carry it to another device")
        let query = DeviceKeychain.attributes(name, Data())
        XCTAssertEqual(query[kSecAttrSynchronizable as String] as? Bool, false, "synchronized through iCloud Keychain")
        XCTAssertEqual(query[kSecAttrService as String] as? String, "org.inkstead.sync")
    }

    func testKeysWaitingForUnlockAreNotNoConnection() {
        XCTAssertFalse(SyncInfo.off.secretsMissing)
        XCTAssertFalse(SyncInfo.off.secretsUnavailable)
        var info = SyncInfo.off
        info.phase = .offline
        info.secretsUnavailable = true
        XCTAssertEqual(SyncFacts.connection(info), SyncFacts.keysWaitForUnlock)
        XCTAssertEqual(SyncFacts.summary(info), SyncFacts.keysWaitForUnlock)
        XCTAssertEqual(info.duringFirstConnect(true).phase, .offline, "shown as Connecting while it waits for unlock")
    }
}
