// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import LocalAuthentication
import Security

/// The library's encryption key kept behind Face ID, Touch ID or Optic ID
/// (SYN-23): a Keychain item on this iPad only, readable after a biometric
/// check, and invalidated when a face or finger is added. The core gives
/// the key out only while unlocked (`encryptionKey`) and takes it back with
/// `unlockEncryptionWithKey`. One item per library id.
enum BiometricKey {
    private static let service = "org.inkstead.app.encryption"
    private static let enabledPrefix = ProtectedSettings.biometricPrefix

    /// Face ID, Touch ID or Optic ID; `nil` when the iPad has none set up.
    static var kind: LABiometryType? {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else { return nil }
        return context.biometryType == .none ? nil : context.biometryType
    }

    /// "Face ID", "Touch ID" or "Optic ID".
    static var name: String {
        switch kind {
        case .touchID: "Touch ID"
        case .opticID: "Optic ID"
        default: "Face ID"
        }
    }

    /// Whether this iPad keeps the key for `libraryID`. Kept apart from the
    /// item itself, so asking doesn't show a prompt.
    static func isEnabled(libraryID: String) -> Bool {
        ProtectedSettings.flag(enabledPrefix + libraryID, default: false)
    }

    private static func query(_ libraryID: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: libraryID,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
        ]
    }

    /// Stores the key after a biometric check. False when it was cancelled
    /// or the Keychain refused.
    static func save(_ key: String, libraryID: String, reason: String) async -> Bool {
        let context = LAContext()
        guard (try? await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)) == true,
              let access = SecAccessControlCreateWithFlags(
                  // Face ID and Touch ID need a passcode already, so this asks for nothing more.
                  nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, .biometryCurrentSet, nil
              )
        else { return false }
        SecItemDelete(query(libraryID) as CFDictionary)
        var item = query(libraryID)
        item[kSecValueData as String] = Data(key.utf8)
        item[kSecAttrAccessControl as String] = access
        item[kSecUseAuthenticationContext as String] = context
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { return false }
        UserDefaults.standard.set(true, forKey: enabledPrefix + libraryID)
        return true
    }

    enum ReadResult {
        case key(String)
        case cancelled
        /// A face or finger was added, or the item is gone: the password is needed.
        case invalidated
    }

    /// Reads the key after a biometric check. The check runs first and its
    /// context goes to the Keychain, so the item's own access control
    /// accepts it without a second prompt.
    static func read(libraryID: String, reason: String) async -> ReadResult {
        let context = LAContext()
        context.localizedReason = reason
        do {
            guard try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)
            else { return .cancelled }
        } catch let error as LAError where [.userCancel, .systemCancel, .appCancel, .userFallback, .authenticationFailed, .biometryLockout].contains(error.code) {
            return .cancelled
        } catch {
            // No face or finger set up any more: the password is needed.
            return .invalidated
        }
        var q = query(libraryID)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        q[kSecUseAuthenticationContext as String] = context
        q[kSecUseOperationPrompt as String] = reason
        let request = q
        // SecItemCopyMatching waits for the prompt: keep it off the main thread.
        let (status, data) = await Task.detached { () -> (OSStatus, Data?) in
            var item: CFTypeRef?
            let status = SecItemCopyMatching(request as CFDictionary, &item)
            return (status, item as? Data)
        }.value
        switch status {
        case errSecSuccess:
            guard let data, let key = String(data: data, encoding: .utf8) else { return .invalidated }
            return .key(key)
        case errSecUserCanceled, errSecAuthFailed:
            return .cancelled
        default:
            remove(libraryID: libraryID)
            return .invalidated
        }
    }

    static func remove(libraryID: String) {
        SecItemDelete(query(libraryID) as CFDictionary)
        UserDefaults.standard.removeObject(forKey: enabledPrefix + libraryID)
    }
}
