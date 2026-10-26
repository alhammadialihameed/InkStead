// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Sync as the stub core fakes it: once turned on, an always-online library
// with this device as its only device. Settings and positions are kept in
// memory and reported through the same events as the core's, so the screens
// can be built and tested without a server.

struct StubSyncState {
    var enabled = false
    var server: String?
    var online = true
    var paused = false
    var lastSyncedMs: Int64 = 0
    var recoveryCode = ""
    var devices: [SyncDevice] = []
    var settings: [String: String] = [:]
    var position: (path: String, pageID: String?)?
    // Same Wi-Fi and own cloud (StubTransports.swift).
    var lanEnabled = LanPreference.isEnabled
    var clouds: Set<CloudService> = []
    var cloudAuth: [String: CloudService] = [:]
}

extension StubLibraryBackend {
    func syncStatus() -> SyncInfo {
        locked {
            let state = syncState
            guard state.enabled else { return .off }
            let phase: SyncPhase = state.online && !state.paused ? .online : .offline
            return SyncInfo(
                phase: phase, server: state.server, pending: 0, lastSyncedMs: state.lastSyncedMs,
                deviceCount: state.devices.count, message: nil,
                transports: Self.stubTransports(state), lanPeers: Self.stubLanPeers(state).count
            )
        }
    }

    func enableSync(serverURL: String, deviceName: String, platform: String) throws -> SyncInfo {
        guard SyncCodes.isValidServerURL(serverURL) else { throw StubError.invalid("server address \(serverURL)") }
        locked {
            if !syncState.enabled {
                syncState.recoveryCode = Self.makeCode(groups: 12)
                syncState.devices = [
                    SyncDevice(id: SyncIdentity.deviceID, name: deviceName, platform: platform, lastSeenMs: nowMs(), isThisDevice: true)
                ]
            }
            syncState.enabled = true
            syncState.server = serverURL
            syncState.lastSyncedMs = nowMs()
        }
        events.post(LibraryEvent(kind: .status, path: nil))
        return syncStatus()
    }

    func disableSync() throws {
        locked {
            syncState.enabled = false
            syncState.server = nil
            syncState.devices = []
            syncState.clouds = []
        }
        events.post(LibraryEvent(kind: .status, path: nil))
    }

    func pairingOffer() throws -> PairingInfo {
        try locked {
            guard syncState.enabled else { throw StubError.invalid("sync is off") }
            // Without a server (same Wi-Fi or own cloud) the offer names no server: "s=lan".
            let server = syncState.server ?? "lan"
            let pair = Self.randomBase64URL(bytes: 16)
            let secret = Self.randomBase64URL(bytes: 32)
            let fingerprint = Self.randomBase64URL(bytes: 8)
            let encoded = server.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=?"))) ?? server
            return PairingInfo(
                qrPayload: "inkstead://pair?v=1&s=\(encoded)&p=\(pair)&k=\(secret)&f=\(fingerprint)",
                code: Self.makeCode(groups: 8),
                expiresMs: nowMs() + 5 * 60 * 1000,
                confirmCode: String(Int.random(in: 100_000..<1_000_000))
            )
        }
    }

    func devices() throws -> [SyncDevice] {
        locked {
            syncState.devices.map { device in
                var device = device
                if device.isThisDevice { device.lastSeenMs = nowMs() }
                return device
            }
        }
    }

    func revokeDevice(id: String) throws {
        try locked {
            guard let device = syncState.devices.first(where: { $0.id == id }) else { throw StubError.notFound(id) }
            guard !device.isThisDevice else { throw StubError.invalid("this device can't revoke itself") }
            syncState.devices.removeAll { $0.id == id }
        }
        events.post(LibraryEvent(kind: .status, path: nil))
    }

    func recoveryCode() throws -> String {
        try locked {
            guard syncState.enabled else { throw StubError.invalid("sync is off") }
            return syncState.recoveryCode
        }
    }

    func setOnline(_ online: Bool) {
        let changed: Bool = locked {
            defer { syncState.online = online }
            return syncState.enabled && syncState.online != online
        }
        if changed { events.post(LibraryEvent(kind: .status, path: nil)) }
    }

    func pauseSync() {
        locked { syncState.paused = true }
    }

    func resumeSync() {
        locked {
            syncState.paused = false
            if syncState.enabled { syncState.lastSyncedMs = nowMs() }
        }
        events.post(LibraryEvent(kind: .status, path: nil))
    }

    func syncNow() {
        locked {
            if syncState.enabled { syncState.lastSyncedMs = nowMs() }
        }
        events.post(LibraryEvent(kind: .status, path: nil))
    }

    func setting(_ key: String) -> String? {
        locked { syncState.settings[key] }
    }

    func setSetting(_ key: String, value: String) throws {
        let changed: Bool = locked {
            defer { syncState.settings[key] = value }
            return syncState.settings[key] != value
        }
        if changed { events.post(LibraryEvent(kind: .settings, path: nil)) }
    }

    func setPosition(path: String, pageID: String?) {
        locked { syncState.position = (path, pageID) }
    }

    /// One device: never anything to continue from elsewhere.
    func handoff() -> HandoffInfo? {
        nil
    }

    /// Groups of four Crockford base32 characters, like the core's codes.
    static func makeCode(groups: Int) -> String {
        let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
        return (0..<groups).map { _ in
            String((0..<4).map { _ in alphabet[Int.random(in: 0..<alphabet.count)] })
        }.joined(separator: "-")
    }

    private static func randomBase64URL(bytes count: Int) -> String {
        let bytes = (0..<count).map { _ in UInt8.random(in: 0...255) }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
