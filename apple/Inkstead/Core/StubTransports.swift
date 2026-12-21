// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Same Wi-Fi and own cloud as the stub core fakes them. With LAN sync on and
// the app in front, one other tablet is always "on the same Wi-Fi". Cloud
// sign-in never opens a browser: the request points at a local redirect, and
// finishing it simply turns the provider on.

extension StubLibraryBackend {
    /// The tablet the stub pretends to see on the network.
    static let fakeLanPeer = LanDevice(id: "d-stub-lan-peer", name: "Galaxy Tab S9 FE", connected: true)

    static func stubLanPeers(_ state: StubSyncState) -> [LanDevice] {
        guard state.enabled, state.lanEnabled, state.online, !state.paused else { return [] }
        return [fakeLanPeer]
    }

    static func stubTransports(_ state: StubSyncState) -> [SyncTransport] {
        guard state.enabled else { return [] }
        var transports: [SyncTransport] = []
        if state.server != nil { transports.append(.server) }
        if !stubLanPeers(state).isEmpty { transports.append(.lan) }
        // As the core's cloud links: connected only while sync runs and the device is online.
        guard state.online, !state.paused else { return transports }
        transports += CloudService.allCases.filter { state.clouds.contains($0) }.map(\.transport)
        if state.webDav != nil { transports.append(.webDav) }
        return transports
    }

    /// The ways set up, connected or not, as the core's `configured_transports`: same Wi-Fi counts while it is on,
    /// also with no other device nearby.
    static func stubConfigured(_ state: StubSyncState) -> [SyncTransport] {
        guard state.enabled else { return [] }
        var configured: [SyncTransport] = []
        if state.server != nil { configured.append(.server) }
        if state.lanEnabled { configured.append(.lan) }
        configured += CloudService.allCases.filter { state.clouds.contains($0) }.map(\.transport)
        if state.webDav != nil { configured.append(.webDav) }
        return configured
    }

    func isLanEnabled() -> Bool {
        locked { syncState.lanEnabled }
    }

    func setLanEnabled(_ enabled: Bool) {
        LanPreference.isEnabled = enabled
        let changed: Bool = locked {
            defer { syncState.lanEnabled = enabled }
            return syncState.lanEnabled != enabled
        }
        if changed { events.post(LibraryEvent(kind: .status, path: nil)) }
    }

    func lanPeers() -> [LanDevice] {
        locked { Self.stubLanPeers(syncState) }
    }

    func enableLanOnlySync(deviceName: String, platform: String) throws -> SyncInfo {
        startStubSync(deviceName: deviceName, platform: platform)
        setLanEnabled(true)
        events.post(LibraryEvent(kind: .status, path: nil))
        return syncStatus()
    }

    func cloudAuthStart(_ service: CloudService, clientID: String, redirectURI: String) throws -> CloudSignInRequest {
        guard !clientID.isEmpty else { throw StubError.invalid("no client id for \(service.name)") }
        guard var components = URLComponents(string: redirectURI), components.scheme != nil else {
            throw StubError.invalid("redirect URI \(redirectURI)")
        }
        let state = UUID().uuidString.lowercased()
        locked { syncState.cloudAuth[state] = service }
        components.queryItems = [URLQueryItem(name: "code", value: "stub"), URLQueryItem(name: "state", value: state)]
        guard let url = components.url else { throw StubError.invalid("redirect URI \(redirectURI)") }
        return CloudSignInRequest(url: url, state: state)
    }

    func cloudAuthFinish(redirectURL: String) throws -> SyncInfo {
        guard let items = URLComponents(string: redirectURL)?.queryItems,
              let state = items.first(where: { $0.name == "state" })?.value else {
            throw StubError.invalid("redirect without a state")
        }
        if let error = items.first(where: { $0.name == "error" })?.value {
            throw StubError.invalid("sign-in refused: \(error)")
        }
        let service: CloudService = try locked {
            guard let service = syncState.cloudAuth.removeValue(forKey: state) else {
                throw StubError.invalid("unknown sign-in")
            }
            return service
        }
        startStubSync(deviceName: SyncIdentity.deviceName, platform: SyncIdentity.platform)
        locked { _ = syncState.clouds.insert(service) }
        events.post(LibraryEvent(kind: .status, path: nil))
        return syncStatus()
    }

    func enableFolderSync(_ service: CloudService, folder: String) throws -> SyncInfo {
        guard service.isFolder, !folder.isEmpty else { throw StubError.invalid("no folder for \(service.name)") }
        startStubSync(deviceName: SyncIdentity.deviceName, platform: SyncIdentity.platform)
        locked { _ = syncState.clouds.insert(service) }
        events.post(LibraryEvent(kind: .status, path: nil))
        return syncStatus()
    }

    /// Any server works with any password except "wrong"; plain http:// only
    /// to a server on the person's own network, as in the core (#877).
    func enableWebDavSync(_ credentials: WebDavCredentials) throws -> SyncInfo {
        if Self.stubNeedsHttps(credentials.url) { throw StubError.insecureTransport }
        if credentials.password.isEmpty || credentials.password == "wrong" {
            throw StubError.invalid(L10n.tr("The server refused the user name or app password."))
        }
        startStubSync(deviceName: SyncIdentity.deviceName, platform: SyncIdentity.platform)
        locked {
            syncState.webDav = (credentials.url, credentials.user)
            syncState.webDavNeedsHttps = false
        }
        events.post(LibraryEvent(kind: .status, path: nil))
        return syncStatus()
    }

    func webDavSyncAccount() -> (url: String, user: String)? {
        locked { syncState.webDav }
    }

    func webDavNeedsHttps() -> Bool {
        locked { syncState.webDav != nil && syncState.webDavNeedsHttps }
    }

    /// http:// to a name or address that is not plainly local.
    static func stubNeedsHttps(_ url: String) -> Bool {
        guard let parts = URLComponents(string: url), parts.scheme?.lowercased() == "http" else { return false }
        let host = (parts.host ?? "").lowercased()
        let local = host == "localhost" || host.hasSuffix(".local") || host.hasPrefix("127.")
            || host.hasPrefix("10.") || host.hasPrefix("192.168.")
        return !local
    }

    func disableWebDavSync() throws {
        locked {
            syncState.webDav = nil
            syncState.webDavNeedsHttps = false
            if syncState.server == nil && syncState.clouds.isEmpty && !syncState.lanEnabled {
                syncState.enabled = false
                syncState.devices = []
            }
        }
        events.post(LibraryEvent(kind: .status, path: nil))
    }

    func disableCloudSync(_ service: CloudService) throws {
        locked {
            syncState.clouds.remove(service)
            // Nothing left to sync through: the fake sync stops.
            if syncState.server == nil && syncState.clouds.isEmpty && syncState.webDav == nil && !syncState.lanEnabled {
                syncState.enabled = false
                syncState.devices = []
            }
        }
        events.post(LibraryEvent(kind: .status, path: nil))
    }

    /// Turns the fake sync on without a server, keeping it when it already runs.
    private func startStubSync(deviceName: String, platform: String) {
        locked {
            if !syncState.enabled {
                syncState.recoveryCode = Self.makeCode(groups: 12)
                syncState.devices = [
                    SyncDevice(id: SyncIdentity.deviceID, name: deviceName, platform: platform, lastSeenMs: nowMs(), isThisDevice: true)
                ]
            }
            syncState.enabled = true
            syncState.lastSyncedMs = nowMs()
        }
    }
}
