// SPDX-License-Identifier: GPL-3.0-or-later

// The core's same Wi-Fi and own cloud API (M2b part 2), adapted to
// SyncTransports.swift. Compiled only when the core framework is linked;
// otherwise StubTransports.swift stands in.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

// MARK: - Conversions

extension SyncTransport {
    init(_ transport: InksteadCore.Transport) {
        switch transport {
        case .server: self = .server
        case .lan: self = .lan
        case .googleDrive: self = .googleDrive
        case .dropbox: self = .dropbox
        }
    }
}

extension CloudService {
    var core: InksteadCore.CloudProvider {
        switch self {
        case .googleDrive: .googleDrive
        case .dropbox: .dropbox
        }
    }
}

extension CloudSignInRequest {
    init(_ request: CloudAuthRequest) throws {
        guard let url = URL(string: request.url) else { throw CloudSignInError.badURL }
        self.init(url: url, state: request.state)
    }
}

// MARK: - LAN adapter

/// The core's LAN adapter (SYN-09): the core asks for advertising and
/// browsing, Bonjour does it, and what Bonjour finds goes back to the core.
/// Holds the library weakly; the library holds the adapter.
final class CoreLanAdapter: InksteadCore.LanAdapter, LanDiscoveryDelegate, @unchecked Sendable {
    private weak var library: InkLibrary?
    private let discovery = BonjourDiscovery()

    init(library: InkLibrary) {
        self.library = library
        discovery.delegate = self
    }

    func startAdvertising(serviceName: String, port: UInt16, txt: [String: String]) {
        discovery.startAdvertising(serviceName: serviceName, port: port, txt: txt)
    }

    func stopAdvertising() {
        discovery.stopAdvertising()
    }

    func startBrowsing() {
        discovery.startBrowsing()
    }

    func stopBrowsing() {
        discovery.stopBrowsing()
    }

    func lanServiceFound(name: String, host: String, port: UInt16, txt: [String: String]) {
        try? library?.lanServiceFound(serviceName: name, host: host, port: port, txt: txt)
    }

    func lanServiceLost(name: String) {
        try? library?.lanServiceLost(serviceName: name)
    }
}

// MARK: - Backend

extension CoreLibraryBackend {
    /// Gives the core its LAN adapter and this device's LAN setting.
    func installLanAdapter() {
        try? library.setLanAdapter(adapter: CoreLanAdapter(library: library))
        try? library.setLanEnabled(enabled: LanPreference.isEnabled)
    }

    func isLanEnabled() -> Bool {
        LanPreference.isEnabled
    }

    func setLanEnabled(_ enabled: Bool) {
        LanPreference.isEnabled = enabled
        try? library.setLanEnabled(enabled: enabled)
    }

    func lanPeers() -> [LanDevice] {
        let peers = (try? library.lanPeers()) ?? []
        return peers.map { LanDevice(id: $0.deviceId, name: $0.name, connected: $0.connected) }
    }

    /// "Same Wi-Fi only": sync turned on without a server address.
    func enableLanOnlySync(deviceName: String, platform: String) throws -> SyncInfo {
        setLanEnabled(true)
        return try SyncInfo(library.enableSync(serverUrl: "", deviceName: deviceName, platform: platform))
    }

    func cloudAuthStart(_ service: CloudService, clientID: String, redirectURI: String) throws -> CloudSignInRequest {
        try CloudSignInRequest(library.cloudAuthStart(provider: service.core, clientId: clientID, redirectUri: redirectURI))
    }

    func cloudAuthFinish(redirectURL: String) throws -> SyncInfo {
        try SyncInfo(library.cloudAuthFinish(redirectUrl: redirectURL))
    }

    func disableCloudSync(_ service: CloudService) throws {
        try library.disableCloudSync(provider: service.core)
    }
}

// MARK: - New device

extension CoreSync {
    /// The sign-in for a device that has no library yet.
    static func cloudAuthStartForJoin(_ service: CloudService, clientID: String, redirectURI: String) throws -> CloudSignInRequest {
        try CloudSignInRequest(
            InksteadCore.cloudAuthStartForJoin(provider: service.core, clientId: clientID, redirectUri: redirectURI)
        )
    }

    /// Joins through the cloud folder once an existing device approves.
    /// Waits for the network and for that approval.
    static func joinLibraryFromCloud(
        _ service: CloudService, clientID: String, redirectURL: String, targetDir: String, appDataDir: String,
        deviceName: String, platform: String
    ) throws -> CoreLibraryBackend {
        let library = try InksteadCore.joinLibraryFromCloud(
            provider: service.core, clientId: clientID, redirectUrl: redirectURL, targetDir: targetDir,
            appDataDir: appDataDir, deviceName: deviceName, platform: platform
        )
        return CoreLibraryBackend(library: library, path: targetDir)
    }
}
#endif
