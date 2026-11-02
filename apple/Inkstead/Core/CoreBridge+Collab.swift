// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Collaboration calls that come before a library is open (M8): joining
// through an invite link and listing the libraries shared with this device.

extension CoreBridge {
    /// Where libraries shared with this device live, one folder each.
    static var sharedLibrariesURL: URL {
        URL.applicationSupportDirectory.appendingPathComponent("Shared libraries", isDirectory: true)
    }

    /// Opens an invite link into the empty folder `path` and asks to join as
    /// `personName`. Waits for the network: call it off the main thread.
    static func startInviteJoin(link: String, path: String, personName: String) throws -> PendingInviteJoin {
        #if canImport(InksteadCore)
        try CoreCollab.startInviteJoin(
            link: link, targetDir: path, appDataDir: SyncIdentity.appDataURL.path(percentEncoded: false),
            personName: personName, deviceName: SyncIdentity.deviceName, platform: SyncIdentity.platform
        )
        #else
        throw StubCollab.notInStub
        #endif
    }

    /// The libraries shared with this device, by name.
    static func sharedLibraries() -> [SharedLibraryRef] {
        #if canImport(InksteadCore)
        CoreCollab.librariesIn(sharedLibrariesURL.path(percentEncoded: false))
        #else
        []
        #endif
    }

    /// True for an invite to a library without a server, joined over the
    /// local network.
    static func isLanInviteLink(_ text: String) -> Bool {
        #if canImport(InksteadCore)
        CoreCollab.isLanInviteLink(text)
        #else
        text.hasPrefix("inkstead://join") && text.contains("s=lan")
        #endif
    }

    /// True for an `inkstead://join` link (or its https form).
    static func isInviteLink(_ text: String) -> Bool {
        #if canImport(InksteadCore)
        CoreCollab.isInviteLink(text)
        #else
        text.hasPrefix("inkstead://join")
        #endif
    }
}
