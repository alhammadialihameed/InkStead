// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
#if canImport(InksteadCore)
import InksteadCore
#endif

extension Error {
    /// The text to show for an error. The core's errors carry a readable
    /// detail, but their generated `localizedDescription` is the Swift value
    /// dump (`InksteadError.Sync(detail: ...)`).
    var userMessage: String {
        #if canImport(InksteadCore)
        if let error = self as? InksteadError {
            switch error {
            case .Io(let detail), .Format(let detail), .NewerVersion(let detail),
                 .NotFound(let detail), .InvalidArgument(let detail), .SecretsMissing(let detail),
                 .SecretsUnavailable(let detail), .InsecureTransport(let detail):
                return detail
            case .Locked, .WrongPassword, .WeakPassword:
                return EncryptionFailure(error).message
            case .Sync(let detail):
                // The core prefixes sync failures with "sync: ".
                return detail.hasPrefix("sync: ") ? String(detail.dropFirst(6)) : detail
            }
        }
        #endif
        return localizedDescription
    }

    /// The core refused a plain http:// address outside the person's own
    /// network (#877). Decided on the error kind, never on its text.
    var needsHttps: Bool {
        #if canImport(InksteadCore)
        if let error = self as? InksteadError, case .InsecureTransport = error { return true }
        #endif
        if let error = self as? StubError, case .insecureTransport = error { return true }
        return false
    }
}
