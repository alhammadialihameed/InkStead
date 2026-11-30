// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Sync as the stub core fakes it: once turned on, an always-online library
// with this device as its first device. Settings and positions are kept in
// memory and reported through the same events as the core's, so the screens
// can be built and tested without a server. A pairing offer is answered by a
// made-up device a moment later, and a join is added by the made-up other
// device a moment after it started.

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
    /// The made-up device that answered the latest offer.
    var request: PairingRequestInfo?
    /// Tests: people who wait to join, and who was let in.
    var joinRequests: [CollabJoinRequest] = []
    var letIn: [String] = []
    /// Counts offers, so a late answer to an earlier one is dropped.
    var offerNumber = 0
    /// The words of the latest offer; a join with other words is refused.
    var offerWords: [String] = []
    /// How long after an offer the made-up device answers; nil never.
    var requestDelay: TimeInterval? = 2
    // Same Wi-Fi and own cloud (StubTransports.swift).
    var lanEnabled = LanPreference.isEnabled
    var clouds: Set<CloudService> = []
    /// Folder sync over WebDAV (SYN-19): the server and user, nil when off.
    var webDav: (url: String, user: String)?
    /// Tests: the running WebDAV sync stopped on plain http (#877).
    var webDavNeedsHttps = false
    var cloudAuth: [String: CloudService] = [:]
    /// Tests: how long a status read takes, as the core's can while sync
    /// holds its database, and how many reads ran on the main thread.
    var statusDelay: TimeInterval = 0
    var statusReadsOnMainThread = 0
    /// Tests: a position another device left, for "Continue where you left off".
    var otherDevicePosition: HandoffInfo?
    /// Front matter the app recorded for PDFs it made (setDocumentMeta).
    var documentMeta: [String: [String: String]] = [:]
}

extension StubLibraryBackend {
    func syncStatus() -> SyncInfo {
        let delay = locked { () -> TimeInterval in
            if Thread.isMainThread { syncState.statusReadsOnMainThread += 1 }
            return syncState.statusDelay
        }
        if delay > 0 { Thread.sleep(forTimeInterval: delay) }
        return locked {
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
            syncState.request = nil
            syncState.clouds = []
            syncState.webDav = nil
        }
        events.post(LibraryEvent(kind: .status, path: nil))
    }

    func pairingOffer() throws -> PairingInfo {
        let (offer, number, delay, hadRequest): (PairingInfo, Int, TimeInterval?, Bool) = try locked {
            guard syncState.enabled else { throw StubError.invalid("sync is off") }
            // Without a server (same Wi-Fi or own cloud) the offer names no server: "s=lan".
            let server = syncState.server ?? "lan"
            let pair = Self.randomBase64URL(bytes: 16)
            let secret = Self.randomBase64URL(bytes: 32)
            let fingerprint = Self.randomBase64URL(bytes: 8)
            let encoded = server.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=?"))) ?? server
            let offer = PairingInfo(
                qrPayload: "inkstead://pair?v=1&s=\(encoded)&p=\(pair)&k=\(secret)&f=\(fingerprint)",
                code: Self.makeCode(groups: 8),
                // Over the LAN only the QR code works, as in the core.
                words: syncState.server == nil ? [] : Self.makeWords(),
                expiresMs: nowMs() + 5 * 60 * 1000
            )
            syncState.offerWords = offer.words
            // A new offer replaces the old one, and whoever answered it.
            let hadRequest = syncState.request != nil
            syncState.request = nil
            syncState.offerNumber += 1
            return (offer, syncState.offerNumber, syncState.requestDelay, hadRequest)
        }
        if hadRequest { events.post(LibraryEvent(kind: .status, path: nil)) }
        if let delay {
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.answerOffer(number)
            }
        }
        return offer
    }

    /// The made-up device scans offer `number`, if it is still the latest.
    private func answerOffer(_ number: Int) {
        let answered: Bool = locked {
            guard syncState.enabled, syncState.offerNumber == number, syncState.request == nil else { return false }
            syncState.request = PairingRequestInfo(
                deviceName: "Pixel Tablet", platform: "android", confirmCode: String(Int.random(in: 100_000..<1_000_000))
            )
            return true
        }
        if answered { events.post(LibraryEvent(kind: .status, path: nil)) }
    }

    func pairingRequest() -> PairingRequestInfo? {
        locked { syncState.request }
    }

    func answerPairing(accept: Bool) throws {
        try locked {
            guard let request = syncState.request else { throw StubError.invalid("no device is waiting") }
            syncState.request = nil
            // The offer works once, either way.
            syncState.offerNumber += 1
            if accept {
                syncState.devices.append(SyncDevice(
                    id: "d-" + UUID().uuidString.lowercased(), name: request.deviceName, platform: request.platform,
                    lastSeenMs: nowMs(), isThisDevice: false
                ))
            }
        }
        events.post(LibraryEvent(kind: .status, path: nil))
    }

    /// Joins the stub's one library as this device: the made-up other device
    /// adds it after `delay` seconds. Six typed words must be those of the
    /// latest offer, when there is one.
    static func startJoin(
        offer: String = "", serverURL: String?, deviceName: String, platform: String, delay: TimeInterval = 3
    ) throws -> StubPendingJoin {
        let typed = SyncCodes.splitWords(offer)
        if typed.count == 6, !SyncCodes.isPairingPayload(offer) {
            let shown = locked { shared.syncState.offerWords }
            if !shown.isEmpty, typed != shown {
                throw StubError.invalid(Self.wrongWords)
            }
        }
        return StubPendingJoin(
            library: .shared, serverURL: serverURL ?? "https://sync.example.org",
            deviceName: deviceName, platform: platform, delay: delay
        )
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

    /// One device: nothing to continue from elsewhere, unless a test set one.
    func handoff() -> HandoffInfo? {
        locked { syncState.otherDevicePosition }
    }

    /// Groups of four Crockford base32 characters, like the core's codes.
    /// The core's sentence for words that do not match.
    static let wrongWords = "These words do not match. Check them on your other device and try again."

    /// Six words like the core's (all from its list).
    static func makeWords() -> [String] {
        let list = ["acid", "bacon", "cider", "donut", "elbow", "fable", "gecko", "hula", "icing", "jolly",
                    "kiwi", "lunar", "mango", "oasis", "quiet", "seven", "tulip", "oval", "yoyo", "zoom"]
        return (0..<6).map { _ in list.randomElement() ?? "acid" }
    }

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

/// A join the made-up other device adds after a delay, unless it is cancelled first.
final class StubPendingJoin: PendingJoin, @unchecked Sendable {
    let confirmCode = String(Int.random(in: 100_000..<1_000_000))

    private let delay: TimeInterval
    /// What the made-up other device's yes does here.
    private let join: () throws -> LibraryBackend
    private let cancelled = NSCondition()
    private var isCancelled = false

    convenience init(library: StubLibraryBackend, serverURL: String, deviceName: String, platform: String, delay: TimeInterval) {
        self.init(delay: delay) {
            _ = try library.enableSync(serverURL: serverURL, deviceName: deviceName, platform: platform)
            return library
        }
    }

    init(delay: TimeInterval, join: @escaping () throws -> LibraryBackend) {
        self.delay = delay
        self.join = join
    }

    func finish() throws -> LibraryBackend {
        cancelled.lock()
        let deadline = Date(timeIntervalSinceNow: delay)
        while !isCancelled, cancelled.wait(until: deadline) {}
        let stop = isCancelled
        cancelled.unlock()
        if stop { throw StubError.invalid("the join was cancelled") }
        return try join()
    }

    func cancel() {
        cancelled.lock()
        isCancelled = true
        cancelled.broadcast()
        cancelled.unlock()
    }
}
