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
        case .iCloud: self = .iCloud
        case .googleDrive: self = .googleDrive
        case .oneDrive: self = .oneDrive
        case .dropbox: self = .dropbox
        case .webDav: self = .webDav
        }
    }
}

extension CloudService {
    var core: InksteadCore.CloudProvider {
        switch self {
        case .iCloud: .iCloud
        case .googleDrive: .googleDrive
        case .oneDrive: .oneDrive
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

    /// The name and platform turn sync on when it was off, as in enableSync.
    func cloudAuthFinish(redirectURL: String) throws -> SyncInfo {
        try SyncInfo(library.cloudAuthFinish(
            redirectUrl: redirectURL, deviceName: SyncIdentity.deviceName, platform: SyncIdentity.platform
        ))
    }

    func disableCloudSync(_ service: CloudService) throws {
        try library.disableCloudSync(provider: service.core)
    }

    func enableFolderSync(_ service: CloudService, folder: String) throws -> SyncInfo {
        try SyncInfo(library.enableFolderSync(
            provider: service.core, folder: folder, deviceName: SyncIdentity.deviceName, platform: SyncIdentity.platform
        ))
    }

    func enableWebDavSync(_ credentials: WebDavCredentials) throws -> SyncInfo {
        try SyncInfo(library.enableWebdavSync(
            url: credentials.url, user: credentials.user, password: credentials.password,
            deviceName: SyncIdentity.deviceName, platform: SyncIdentity.platform
        ))
    }

    func webDavSyncAccount() -> (url: String, user: String)? {
        library.webdavSyncAccount().map { ($0.url, $0.user) }
    }

    func webDavNeedsHttps() -> Bool {
        library.webdavNeedsHttps()
    }

    func disableWebDavSync() throws {
        try library.disableCloudSync(provider: .webDav)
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

    /// Starts joining through the cloud folder; an existing device approves
    /// with the same code. Waits for the network.
    static func startJoinFromCloud(
        _ service: CloudService, clientID: String, redirectURL: String, targetDir: String, appDataDir: String,
        deviceName: String, platform: String
    ) throws -> CorePendingJoin {
        let pending = try InksteadCore.startJoinFromCloud(
            provider: service.core, clientId: clientID, redirectUrl: redirectURL, targetDir: targetDir,
            appDataDir: appDataDir, deviceName: deviceName, platform: platform
        )
        return CorePendingJoin(pending, targetDir: targetDir)
    }

    /// Starts joining through a folder provider (iCloud); an existing device
    /// approves with the same code.
    static func startJoinFromFolder(
        _ service: CloudService, folder: String, targetDir: String, appDataDir: String, deviceName: String, platform: String
    ) throws -> CorePendingJoin {
        let pending = try InksteadCore.startJoinFromFolder(
            provider: service.core, folder: folder, targetDir: targetDir, appDataDir: appDataDir,
            deviceName: deviceName, platform: platform
        )
        return CorePendingJoin(pending, targetDir: targetDir)
    }

    /// Joins through folder sync over WebDAV (SYN-19). Waits for the network.
    static func startJoinFromWebDav(
        _ credentials: WebDavCredentials, targetDir: String, appDataDir: String, deviceName: String, platform: String
    ) throws -> CorePendingJoin {
        let pending = try InksteadCore.startJoinFromWebdav(
            url: credentials.url, user: credentials.user, password: credentials.password, targetDir: targetDir,
            appDataDir: appDataDir, deviceName: deviceName, platform: platform
        )
        return CorePendingJoin(pending, targetDir: targetDir)
    }
}
#endif
