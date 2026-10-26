// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

extension CoreBridge {
    /// The sign-in for joining a library through the person's own cloud
    /// (SYN-29) on a device that has no library yet.
    static func cloudSignInForJoin(_ service: CloudService) throws -> CloudSignInRequest {
        guard service.isConfigured else { throw CloudSignInError.notConfigured }
        #if canImport(InksteadCore)
        return try CoreSync.cloudAuthStartForJoin(service, clientID: service.clientID, redirectURI: service.redirectURI)
        #else
        return try StubLibraryBackend.shared.cloudAuthStart(service, clientID: service.clientID, redirectURI: service.redirectURI)
        #endif
    }

    /// Starts joining the library in the person's cloud folder into the empty
    /// folder `path`, after the sign-in redirected to `redirectURL`. Leaves a
    /// join request there that the library's other devices show with the same
    /// code; then `finish` waits for their answer, as for a QR code. Waits for
    /// the network: call it off the main thread.
    static func startJoinFromCloud(_ service: CloudService, redirectURL: String, path: String, deviceName: String) throws -> PendingJoin {
        #if canImport(InksteadCore)
        let pending = try CoreSync.startJoinFromCloud(
            service, clientID: service.clientID, redirectURL: redirectURL, targetDir: path,
            appDataDir: SyncIdentity.appDataURL.path(percentEncoded: false),
            deviceName: deviceName, platform: SyncIdentity.platform
        )
        return RegisteringJoin(pending, path: path)
        #else
        let stub = StubLibraryBackend.shared
        return StubPendingJoin(delay: 3) {
            _ = try stub.cloudAuthFinish(redirectURL: redirectURL)
            return stub
        }
        #endif
    }
}
