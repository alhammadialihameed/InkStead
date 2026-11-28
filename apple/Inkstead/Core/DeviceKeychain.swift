// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Security
#if canImport(InksteadCore)
import InksteadCore
#endif

// ADR 0002, spec 08 privacy point 6, SYN-03: the device's sync keys and cloud accounts live in the Keychain, not in
// files. The core asks for them by name (`sync/<library id>`, `cloud/<library id>`) through the SecretStore the app
// registers at launch, and moves the ones an earlier version kept in files (read back before the file loses them).
//
// Each item stays on this device: AfterFirstUnlockThisDeviceOnly (sync runs in the background after the first unlock)
// and not synchronizable, so neither iCloud Keychain nor a backup restored to another device carries it. A device
// whose Keychain lost the items does not get new keys: the core reports SecretsMissing and Sync settings offers the
// recovery code. Before the first unlock the Keychain cannot be read: that is SecretsUnavailable, and sync starts at
// the next resume.

enum DeviceKeychain {
    static let service = "org.inkstead.sync"

    /// The query for one item: a generic password of this service, never synchronized.
    static func query(_ name: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: name,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
        ]
    }

    /// What a new item is written with: readable after the first unlock, on this device only.
    static func attributes(_ name: String, _ value: Data) -> [String: Any] {
        var q = query(name)
        q[kSecValueData as String] = value
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return q
    }

    /// What the Keychain answered for an item.
    enum Read: Equatable {
        case found(Data)
        case notFound
        /// Not readable now: before the first unlock the Keychain answers errSecInteractionNotAllowed. Never taken
        /// for lost keys: sync waits for the next resume instead of offering the recovery code.
        case unavailable
    }

    static func read(_ name: String) -> Read {
        var q = query(name)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        return read(status: status, data: result as? Data)
    }

    /// Only errSecItemNotFound means the item is gone; every other failure is unavailable.
    static func read(status: OSStatus, data: Data?) -> Read {
        switch status {
        case errSecSuccess:
            guard let data else { return .unavailable }
            return .found(data)
        case errSecItemNotFound:
            return .notFound
        default:
            return .unavailable
        }
    }

    static func get(_ name: String) -> Data? {
        guard case .found(let data) = read(name) else { return nil }
        return data
    }

    /// Replaces the item (delete, then add, so the accessibility is always the one above).
    static func set(_ name: String, _ value: Data) -> Bool {
        SecItemDelete(query(name) as CFDictionary)
        return SecItemAdd(attributes(name, value) as CFDictionary, nil) == errSecSuccess
    }

    static func remove(_ name: String) {
        SecItemDelete(query(name) as CFDictionary)
    }

    /// The accessibility an item was written with, for the tests.
    static func accessibility(_ name: String) -> String? {
        var q = query(name)
        q[kSecReturnAttributes as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
              let attributes = result as? [String: Any] else { return nil }
        return attributes[kSecAttrAccessible as String] as? String
    }

    /// Registers the Keychain with the core, before any library opens (InksteadApp.init).
    static func register() {
        #if canImport(InksteadCore)
        setSecretStore(store: CoreSecretStore())
        #endif
    }
}

#if canImport(InksteadCore)
/// The core's SecretStore on the Keychain.
final class CoreSecretStore: SecretStore, @unchecked Sendable {
    func get(name: String) -> SecretRead {
        switch DeviceKeychain.read(name) {
        case .found(let value): return .found(value: value)
        case .notFound: return .notFound
        case .unavailable: return .unavailable
        }
    }
    func set(name: String, value: Data) -> Bool { DeviceKeychain.set(name, value) }
    func remove(name: String) { DeviceKeychain.remove(name) }
}
#endif

extension SyncInfo {
    /// Set up to sync, but this device's keys are gone from the Keychain (it was reset): Sync settings offers the
    /// recovery code. The core says so in the status (ADR 0002).
    var secretsMissing: Bool {
        phase == .error && (message?.hasPrefix("sync keys missing") ?? false)
    }
}
