// SPDX-License-Identifier: GPL-3.0-or-later

// The core's cloud folder API (M8), adapted to CloudFolderTypes.swift.
// Compiled only when the core framework is linked; otherwise
// StubCloudFolder.swift stands in.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

extension CloudFolderInfo {
    init(_ status: CloudFolderStatus) {
        self.init(notLocal: status.notLocal, waiting: status.waiting)
    }
}

extension CloudFolderDevice {
    init(_ device: CloudDevice) {
        self.init(id: device.id, name: device.name, platform: device.platform,
                  lastWriteMs: device.lastWriteMs, isThisDevice: device.thisDevice)
    }
}

extension CoreLibraryBackend: CloudFolderBackend {
    var isCloudFolder: Bool { library.isCloudFolder() }

    func rescan() throws -> CloudFolderInfo {
        try CloudFolderInfo(library.rescan())
    }

    func cloudDevices() throws -> [CloudFolderDevice] {
        try library.cloudFolderDevices().map(CloudFolderDevice.init)
    }

    func setDeviceInfo(name: String, platform: String) throws {
        try library.setCloudDeviceInfo(name: name, platform: platform)
    }
}

extension CoreSync {
    /// `Notes/Diagram (conflict iPad 2026-10-31 1405).png`.
    static func conflictCopyName(path: String, deviceName: String, atMs: Int64) -> String {
        InksteadCore.conflictCopyName(path: path, deviceName: deviceName, atMs: atMs)
    }

    /// Files the core rebuilds from its log need no conflict copy.
    static func rebuiltFromLog(path: String) -> Bool {
        InksteadCore.rebuiltFromLog(path: path)
    }
}
#endif
