// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// App-side types for the sync API of the core (M2b). They mirror the UniFFI
// records (SyncState, SyncStatus, DeviceInfo, PairingOffer, Handoff, TextEdit,
// ChangeKind, LibraryChange) under their own names, like InkTypes.swift does
// for ink. Only CoreAdapter.swift converts.

enum SyncPhase: String, Hashable {
    case off, connecting, online, offline, error
}

/// The sync status of the open library (SYN-12).
struct SyncInfo: Equatable {
    var phase: SyncPhase
    /// The server URL, nil when sync is off.
    var server: String?
    /// Local updates the server has not acknowledged yet.
    var pending: Int
    /// Last time everything was in step, Unix milliseconds; 0 for never.
    var lastSyncedMs: Int64
    var deviceCount: Int
    /// A human-readable error from the core, in English.
    var message: String?
    /// The ways updates travel right now (server, same Wi-Fi, own cloud).
    var transports: [SyncTransport] = []
    /// The ways this device is set up to sync through, connected or not (the core's `configured_transports`).
    /// Same Wi-Fi with no other device nearby, or a cloud that hasn't answered yet after a launch, is here but not
    /// in `transports`.
    var configured: [SyncTransport] = []
    /// Devices of this library seen on the same network.
    var lanPeers: Int = 0
    /// The other device whose change arrived last (its `SyncDevice.id`);
    /// nil until one arrived ("Last change from …", flow 7).
    var lastChangeDevice: String? = nil
    /// When that change arrived, Unix milliseconds; 0 for never.
    var lastChangeMs: Int64 = 0
    /// Set up to sync, but this device's keys are gone from the Keychain (it was reset): Sync settings offers the
    /// recovery code (ADR 0002). From the core's `sync_secrets_missing()`.
    var secretsMissing = false
    /// Set up to sync, but the keys cannot be read until the device is unlocked: sync starts when the app comes back.
    var secretsUnavailable = false

    static let off = SyncInfo(phase: .off, server: nil, pending: 0, lastSyncedMs: 0, deviceCount: 0, message: nil)

    var isEnabled: Bool { phase != .off }

    var lastSynced: Date? {
        lastSyncedMs > 0 ? Date(timeIntervalSince1970: Double(lastSyncedMs) / 1000) : nil
    }

    /// Same Wi-Fi is the only way set up and no other device is on this network. The core calls that offline (and,
    /// in the first seconds after a launch, connecting), but nothing is wrong and nothing can be sent yet: the
    /// changes go as soon as another device of the library shows up.
    var isAloneOnWiFi: Bool {
        (phase == .offline || phase == .connecting) && !secretsUnavailable && ways == [.lan] && lanPeers == 0
    }

    /// What the status icon shows (SYN-12 table).
    var health: SyncHealth {
        if isAloneOnWiFi { return .noDeviceNearby }
        return switch phase {
        case .off: .off
        case .connecting: pending > 0 ? .sending(pending) : .connecting
        case .online: pending > 0 ? .sending(pending) : .upToDate
        case .offline: .offline(pending)
        case .error: .attention(message)
        }
    }

    /// The states this device goes through without anyone doing something: in step, sending, connecting, out of
    /// reach and an error.
    var statesByItself: [SyncInfo] {
        [(SyncPhase.online, 0), (.online, max(pending, 1)), (.connecting, 0), (.offline, 0), (.error, 0)].map { phase, pending in
            var info = self
            info.phase = phase
            info.pending = pending
            return info
        }
    }

    /// While the first connection after launch is tried, "Offline" is not
    /// news yet: it shows as Connecting (item C4). Other states stay.
    func duringFirstConnect(_ active: Bool) -> SyncInfo {
        guard active, phase == .offline, !secretsUnavailable else { return self }
        var info = self
        info.phase = .connecting
        info.message = nil
        return info
    }

    /// The server's host name for display ("sync.example.nl").
    var serverHost: String? {
        guard let server else { return nil }
        return URL(string: server)?.host() ?? server
    }
}

/// The status icon's states (SYN-12). "Direct" (LAN) comes with SYN-09.
enum SyncHealth: Equatable {
    case off
    case upToDate
    case sending(Int)
    case connecting
    case offline(Int)
    /// Same Wi-Fi only, and no other device on this network right now (`SyncInfo.isAloneOnWiFi`).
    case noDeviceNearby
    case attention(String?)
}

/// One device of the person (SYN-08).
struct SyncDevice: Identifiable, Hashable, Sendable {
    let id: String
    var name: String
    /// "ipados", "ios", "android" or "harmonyos".
    var platform: String
    var lastSeenMs: Int64
    var isThisDevice: Bool
    /// Deterministic cryptographic fingerprint of the device public key
    /// (SYN-07): 6 groups of 4 uppercase hex characters.
    var fingerprint: String = ""
    /// Unix milliseconds when this device joined sync; 0 when unknown.
    var joinedMs: Int64 = 0

    var lastSeen: Date? {
        lastSeenMs > 0 ? Date(timeIntervalSince1970: Double(lastSeenMs) / 1000) : nil
    }

    var joined: Date? {
        joinedMs > 0 ? Date(timeIntervalSince1970: Double(joinedMs) / 1000) : nil
    }

    /// The platform's own name; not translated.
    var platformName: String {
        switch platform {
        case "ipados": "iPadOS"
        case "ios": "iOS"
        case "android": "Android"
        case "harmonyos": "HarmonyOS"
        default: platform
        }
    }

    var systemImage: String {
        switch platform {
        case "ios": "iphone"
        case "android", "harmonyos": "rectangle.portrait"
        default: "ipad"
        }
    }
}

/// Detailed view of one paired device (SYN-07).
struct SyncDeviceDetails: Identifiable, Hashable, Sendable {
    let id: String
    var name: String
    /// "ipados", "ios", "android" or "harmonyos".
    var platform: String
    var lastSeenMs: Int64
    var isThisDevice: Bool
    /// Deterministic cryptographic fingerprint of the device public key:
    /// 6 groups of 4 uppercase hex characters.
    var fingerprint: String
    /// Unix milliseconds when this device joined sync; 0 when unknown.
    var joinedMs: Int64
    /// Transports this device syncs through.
    var transports: [SyncTransport]
    /// Local changes waiting to upload (for this device; 0 for remote peers).
    var pending: Int
    /// Whether this device is currently connected or recently seen.
    var online: Bool

    var lastSeen: Date? {
        lastSeenMs > 0 ? Date(timeIntervalSince1970: Double(lastSeenMs) / 1000) : nil
    }

    var joined: Date? {
        joinedMs > 0 ? Date(timeIntervalSince1970: Double(joinedMs) / 1000) : nil
    }

    var device: SyncDevice {
        SyncDevice(
            id: id, name: name, platform: platform, lastSeenMs: lastSeenMs,
            isThisDevice: isThisDevice, fingerprint: fingerprint, joinedMs: joinedMs
        )
    }

    var platformName: String { device.platformName }
    var systemImage: String { device.systemImage }
}

/// Outcome of moving a synced library to another inkstead-sync server (SYN-27).
struct MoveSyncServerResult: Equatable, Sendable {
    var previousServer: String?
    var newServer: String
    /// Library-relative paths of files not present locally that could not be
    /// uploaded to the new server from this device.
    var unmovableFiles: [String]
    var oldServerDeleted: Bool
    var oldServerDeleteError: String?
    var status: SyncInfo
}

/// Severity of a recent sync notice shown in Diagnostics.
enum SyncNoticeSeverity: String, Hashable, Sendable {
    case info, warning, error
}

/// One recent sync notice shown in Diagnostics › Recent notices.
struct SyncNoticeInfo: Identifiable, Hashable, Sendable {
    let id: UInt64
    var timestampMs: Int64
    var level: SyncNoticeSeverity
    var code: String
    var message: String
    var detail: String?

    var timestamp: Date {
        Date(timeIntervalSince1970: Double(timestampMs) / 1000)
    }
}

/// What "Add a device" shows: a QR code and the same offer as a typed code (SYN-06).
struct PairingInfo: Equatable {
    /// Encoded as a QR code as it is.
    var qrPayload: String
    /// Eight groups, for devices without a camera.
    var code: String
    /// Six words for a device without a camera (SYN-06 step 10), in this
    /// order; empty for a library without a server.
    var words: [String] = []
    var expiresMs: Int64

    var expires: Date { Date(timeIntervalSince1970: Double(expiresMs) / 1000) }
}

/// A new device that answered the offer and waits to be added (SYN-06).
/// It gets the keys only once the person taps Add here.
struct PairingRequestInfo: Equatable {
    /// Names this request, so `answerPairing` only answers the one shown.
    var id: String
    var deviceName: String
    /// "ipados", "ios", "android" or "harmonyos".
    var platform: String
    /// The 6 digits both devices show, to compare before adding.
    var confirmCode: String

    /// The waiting device as the device list shows it, for its symbol.
    var device: SyncDevice {
        SyncDevice(id: "", name: deviceName, platform: platform, lastSeenMs: 0, isThisDevice: false)
    }
}

/// A join on the new device that waits for the other device's person to
/// tap Add (SYN-06): show `confirmCode`, then call `finish` off the main thread.
protocol PendingJoin: AnyObject, Sendable {
    /// The 6 digits the other device shows too.
    var confirmCode: String { get }
    /// Waits until the other device added this one (up to 5 minutes), then
    /// opens the library. Throws when it turned this device away or `cancel` was called.
    func finish() throws -> LibraryBackend
    func cancel()
}

/// The latest position on another device, newer than this device's (SYN-11).
struct HandoffInfo: Equatable {
    var path: String
    var pageID: String?
    var deviceName: String
    var atMs: Int64

    var at: Date { Date(timeIntervalSince1970: Double(atMs) / 1000) }
}

/// A text change another device made to an open note, in UTF-16 offsets.
struct RemoteTextEdit: Equatable {
    var start: Int
    var length: Int
    var text: String
}

enum LibraryEventKind: Hashable {
    /// Folders or items changed: refresh lists.
    case tree
    /// The content of `path` changed.
    case document
    case status
    case settings
    case handoff
    /// Someone else's presence changed (M8).
    case presence
    /// People, invites or join requests of a shared library changed (M8).
    case members
}

/// A change the core reports, usually because another device synced.
struct LibraryEvent: Hashable {
    var kind: LibraryEventKind
    var path: String?
}

// MARK: - Events

/// Fans the core's single observer out to every listener: each window's
/// store and its open editors. Handlers run on the thread that posts, which
/// for the core is one of its own threads.
final class LibraryEventHub: @unchecked Sendable {
    typealias Handler = @Sendable (LibraryEvent) -> Void

    private let lock = NSLock()
    private var handlers: [UUID: Handler] = [:]

    func subscribe(_ handler: @escaping Handler) -> LibraryEventSubscription {
        let id = UUID()
        lock.lock()
        handlers[id] = handler
        lock.unlock()
        return LibraryEventSubscription { [weak self] in
            guard let self else { return }
            self.lock.lock()
            self.handlers[id] = nil
            self.lock.unlock()
        }
    }

    func post(_ event: LibraryEvent) {
        lock.lock()
        let current = Array(handlers.values)
        lock.unlock()
        for handler in current {
            handler(event)
        }
    }
}

/// Ends its subscription when released.
final class LibraryEventSubscription {
    private let cancel: () -> Void

    init(cancel: @escaping () -> Void) {
        self.cancel = cancel
    }

    deinit {
        cancel()
    }
}

// MARK: - Backend

/// Sync for the open library (M2b). Calls never wait for the network; the
/// core does that work on its own threads and reports through `events`.
protocol SyncBackend: AnyObject {
    var events: LibraryEventHub { get }

    func syncStatus() -> SyncInfo
    /// First device: creates the keys and uploads the library.
    func enableSync(serverURL: String, deviceName: String, platform: String) throws -> SyncInfo
    /// Stops syncing on this device; the files stay.
    func disableSync() throws
    /// Moves a synced library to another inkstead-sync server (SYN-27).
    /// Waits for the network: call it off the main thread.
    func moveSyncServer(serverURL: String, inviteToken: String?, deleteFromOldServer: Bool) throws -> MoveSyncServerResult
    /// Deletes this library's data from a previous sync server after moving (SYN-27).
    /// Waits for the network: call it off the main thread.
    func deleteOldSyncServer(oldServerURL: String) throws
    /// On a device that already syncs.
    func pairingOffer() throws -> PairingInfo
    /// The device that answered the offer, waiting to be added. A `.status`
    /// event comes when it appears and when it goes.
    func pairingRequest() -> PairingRequestInfo?
    /// Adds the waiting device (only then it gets the keys) or turns it away.
    func answerPairing(id: String, accept: Bool) throws
    func devices() throws -> [SyncDevice]
    /// Detailed information for one paired device (SYN-07).
    func deviceDetails(id: String) -> SyncDeviceDetails?
    /// Recent sync notices for Diagnostics › Recent notices (newest first).
    func syncNotices() -> [SyncNoticeInfo]
    /// Clears all stored recent sync notices for this library.
    func clearSyncNotices() throws
    /// Rotates the library key (SYN-08).
    func revokeDevice(id: String) throws
    func recoveryCode() throws -> String
    /// From the network monitor.
    func setOnline(_ online: Bool)
    /// App in the background.
    func pauseSync()
    /// App in the foreground; also rescans the folder for outside changes (SYN-02).
    func resumeSync()
    func syncNow()

    /// Synced settings (SYN-10), as JSON text.
    func setting(_ key: String) -> String?
    func setSetting(_ key: String, value: String) throws
    /// Where the person is, for "Continue where you left off" (SYN-11).
    func setPosition(path: String, pageID: String?)
    func handoff() -> HandoffInfo?
}

// MARK: - Remote text edits

/// Applies another device's edits to the text an editor shows, keeping the
/// person's selection on the same characters.
enum RemoteEdits {
    struct Result: Equatable {
        var text: String
        var selection: NSRange
    }

    static func apply(_ edits: [RemoteTextEdit], to text: String, selection: NSRange) -> Result {
        let buffer = NSMutableString(string: text)
        var start = selection.location
        var end = selection.location + selection.length
        for edit in edits {
            let length = buffer.length
            let location = min(max(0, edit.start), length)
            let removed = min(max(0, edit.length), length - location)
            let range = NSRange(location: location, length: removed)
            buffer.replaceCharacters(in: range, with: edit.text)
            let inserted = (edit.text as NSString).length
            start = shift(start, by: range, inserted: inserted)
            end = shift(end, by: range, inserted: inserted)
        }
        let total = buffer.length
        start = min(max(0, start), total)
        end = min(max(start, end), total)
        return Result(text: buffer as String, selection: NSRange(location: start, length: end - start))
    }

    /// A position after replacing `range` with `inserted` characters. Text
    /// inserted exactly at the position lands after it, so the cursor stays
    /// where the person left it.
    static func shift(_ position: Int, by range: NSRange, inserted: Int) -> Int {
        if position <= range.location { return position }
        if position >= range.location + range.length { return position + inserted - range.length }
        return range.location + inserted
    }
}

// MARK: - Codes

enum SyncCodes {
    /// A typed code as the core takes it: trimmed, with runs of spaces and
    /// line breaks collapsed to one space. The core reads the groups itself.
    static func cleaned(_ code: String) -> String {
        code.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
    }

    /// True when the typed code has enough characters to try (eight groups
    /// of at least two, ignoring separators).
    static func looksComplete(_ code: String) -> Bool {
        code.filter { $0.isLetter || $0.isNumber }.count >= 16
    }

    /// The 6-digit confirmation code in two groups, "123 456". Anything
    /// else is shown as it came.
    static func formattedConfirmCode(_ code: String) -> String {
        let digits = code.filter(\.isNumber)
        guard digits.count == 6 else { return code }
        return "\(digits.prefix(3)) \(digits.suffix(3))"
    }

    /// The words of pasted or typed text, without numbering and punctuation
    /// ("1. bacon, 2. cider" is ["bacon", "cider"]).
    static func splitWords(_ text: String) -> [String] {
        text.split(whereSeparator: { !($0.isLetter || $0 == "-") })
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "-")).lowercased() }
            .filter { !$0.isEmpty }
    }

    /// `words` after `typed` went into field `index`, and the field to go
    /// on to (nil: stay). Several words at once (pasted, or a word and a
    /// space) fill this field and the next ones; one word replaces the field.
    static func typeWord(_ words: [String], at index: Int, typed: String) -> (words: [String], next: Int?) {
        var out = words
        let parts = splitWords(typed)
        let endsWithSpace = typed.last.map { $0.isWhitespace || $0 == "," } ?? false
        guard parts.count > 1 || (endsWithSpace && parts.count == 1) else {
            out[index] = typed.trimmingCharacters(in: .whitespaces)
            return (out, nil)
        }
        let fits = parts.prefix(words.count - index)
        for (offset, part) in fits.enumerated() {
            out[index + offset] = part
        }
        return (out, index + fits.count)
    }

    /// The six words as the core takes them, one space apart.
    static func joinedWords(_ words: [String]) -> String {
        words.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.joined(separator: " ")
    }

    /// True for something the camera read that is an Inkstead pairing offer.
    static func isPairingPayload(_ text: String) -> Bool {
        text.lowercased().hasPrefix("inkstead://pair?")
    }

    /// The server URL in a pairing payload, nil for "lan" or none.
    static func server(inPairingPayload text: String) -> String? {
        guard let components = URLComponents(string: text),
              let value = components.queryItems?.first(where: { $0.name == "s" })?.value,
              value != "lan", !value.isEmpty else { return nil }
        return value
    }

    /// Adds `https://` to a bare host name and trims spaces and a trailing slash.
    static func serverURL(_ typed: String) -> String {
        var value = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return "" }
        if !value.contains("://") { value = "https://" + value }
        while value.hasSuffix("/") { value.removeLast() }
        return value
    }

    /// Whether the address can be used: http(s) with a host.
    static func isValidServerURL(_ value: String) -> Bool {
        guard let url = URL(string: value), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http", let host = url.host(), !host.isEmpty else { return false }
        return true
    }
}
