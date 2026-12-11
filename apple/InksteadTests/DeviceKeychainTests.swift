// SPDX-License-Identifier: GPL-3.0-or-later

import Security
import XCTest
@testable import Inkstead

/// Whether the test host can use the Keychain at all. A host built with `CODE_SIGNING_ALLOWED=NO` has no entitlements,
/// so every Keychain call fails with errSecMissingEntitlement; an ad-hoc signed host (`CODE_SIGN_IDENTITY=-`) and the
/// app itself have them. The Keychain tests run wherever this is true and say why where it is not.
enum KeychainHost {
    static let hasEntitlement: Bool = {
        let probe: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "org.inkstead.tests.probe",
            kSecAttrAccount as String: UUID().uuidString,
            kSecValueData as String: Data([0]),
        ]
        let status = SecItemAdd(probe as CFDictionary, nil)
        SecItemDelete(probe as CFDictionary)
        return status != errSecMissingEntitlement
    }()

    static let skipReason = "the test host is not code signed, so it has no Keychain entitlement (sign it ad hoc with CODE_SIGN_IDENTITY=-)"
}

/// ADR 0002: the device's sync keys in the Keychain, on this device only. The move from the files, its idempotency,
/// a refusing keystore, a reset one (SecretsMissing) and a restore are the core's tests (sync/config.rs); these check
/// the Apple store under them.
final class DeviceKeychainTests: XCTestCase {
    // Not `name`: XCTestCase has its own (the test's name).
    private var itemName = ""

    override func setUp() {
        itemName = "test/\(UUID().uuidString)"
    }

    override func tearDown() {
        DeviceKeychain.remove(itemName)
    }

    func testAnItemRoundTripsAndGoes() throws {
        try XCTSkipUnless(KeychainHost.hasEntitlement, KeychainHost.skipReason)
        XCTAssertNil(DeviceKeychain.get(itemName))
        XCTAssertTrue(DeviceKeychain.set(itemName, Data([1, 2, 3])))
        XCTAssertEqual(DeviceKeychain.get(itemName), Data([1, 2, 3]))
        XCTAssertTrue(DeviceKeychain.set(itemName, Data([4])), "replacing failed")
        XCTAssertEqual(DeviceKeychain.get(itemName), Data([4]))
        DeviceKeychain.remove(itemName)
        XCTAssertNil(DeviceKeychain.get(itemName))
    }

    func testALockedKeychainIsNotLostKeys() throws {
        try XCTSkipUnless(KeychainHost.hasEntitlement, KeychainHost.skipReason)
        XCTAssertEqual(DeviceKeychain.read(itemName), .notFound)
        XCTAssertEqual(DeviceKeychain.read(status: errSecItemNotFound, data: nil), .notFound)
        XCTAssertEqual(DeviceKeychain.read(status: errSecInteractionNotAllowed, data: nil), .unavailable,
                       "before the first unlock the keys would be taken for lost")
        XCTAssertEqual(DeviceKeychain.read(status: errSecSuccess, data: Data([1])), .found(Data([1])))
        XCTAssertTrue(DeviceKeychain.set(itemName, Data([2])))
        XCTAssertEqual(DeviceKeychain.read(itemName), .found(Data([2])))
    }

    func testItemsStayOnThisDevice() throws {
        try XCTSkipUnless(KeychainHost.hasEntitlement, KeychainHost.skipReason)
        XCTAssertTrue(DeviceKeychain.set(itemName, Data([9])))
        XCTAssertEqual(DeviceKeychain.accessibility(itemName), kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String,
                       "not a ThisDeviceOnly item: a backup could carry it to another device")
        let query = DeviceKeychain.attributes(itemName, Data())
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
