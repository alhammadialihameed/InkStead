// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// How Add a device adds one, from the ways this library syncs. Without a server the core offers the code over the
/// local network only (core `sync::pairing_offer`), so a library that syncs only through a cloud folder (iCloud,
/// Google Drive, OneDrive, Dropbox) adds a device through that folder instead: the new device asks with "Join through
/// your own cloud" (SYN-29) and this one says yes. Pure, for the tests.
enum AddDeviceWay: Equatable {
    /// The QR code or the typed code (Pair A1): a server, or the same Wi-Fi.
    case code
    /// The steps for joining through this cloud, with the code as a choice for the same Wi-Fi.
    case cloud(CloudService)

    static func way(for transports: [SyncTransport]) -> AddDeviceWay {
        if transports.contains(.server) || transports.contains(.lan) { return .code }
        // iCloud first where several clouds are on: it needs no sign-in on an Apple device.
        let clouds = CloudService.allCases.filter { transports.contains($0.transport) }
        if let cloud = clouds.first(where: { $0 == .iCloud }) ?? clouds.first { return .cloud(cloud) }
        return .code
    }
}
