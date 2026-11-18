// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Cloud folders without the core: the stub keeps its library in memory, so a
// picked folder only changes what Settings shows, and a rescan finds nothing.
// No other device writes to it, so the device list is this device alone.

extension StubLibraryBackend: CloudFolderBackend {
    var isCloudFolder: Bool { LibraryPlace.folder != nil }

    func rescan() throws -> CloudFolderInfo { .empty }

    func cloudDevices() throws -> [CloudFolderDevice] {
        var me = StubCloudDevice.info
        if me.name.isEmpty { me = (SyncIdentity.deviceName, SyncIdentity.platform) }
        return [CloudFolderDevice(id: SyncIdentity.deviceID, name: me.name, platform: me.platform, lastWriteMs: 0, isThisDevice: true)]
    }

    func setDeviceInfo(name: String, platform: String) throws {
        StubCloudDevice.info = (name, platform)
    }
}

/// What the stub was told about this device.
private enum StubCloudDevice {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var stored: (name: String, platform: String) = ("", "")

    static var info: (name: String, platform: String) {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}
