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

    /// Joins the library in the person's cloud folder into the empty folder
    /// `path`, after the sign-in redirected to `redirectURL`. Waits for the
    /// network and for another device to approve: call it off the main thread.
    static func joinLibraryFromCloud(_ service: CloudService, redirectURL: String, path: String) throws -> LibraryBackend {
        #if canImport(InksteadCore)
        let backend = try CoreSync.joinLibraryFromCloud(
            service, clientID: service.clientID, redirectURL: redirectURL, targetDir: path,
            appDataDir: SyncIdentity.appDataURL.path(percentEncoded: false),
            deviceName: SyncIdentity.deviceName, platform: SyncIdentity.platform
        )
        register(backend, path: path)
        return backend
        #else
        let stub = StubLibraryBackend.shared
        _ = try stub.cloudAuthFinish(redirectURL: redirectURL)
        return stub
        #endif
    }
}
