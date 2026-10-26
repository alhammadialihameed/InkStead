// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation
import Network
import dnssd

/// Receives what Bonjour finds on the network. Called on the discovery's own queue.
protocol LanDiscoveryDelegate: AnyObject {
    func lanServiceFound(name: String, host: String, port: UInt16, txt: [String: String])
    func lanServiceLost(name: String)
}

/// Finds the other devices of the library on the same network and makes this
/// one findable (SYN-09), without the multicast entitlement: everything goes
/// through the system's mDNS responder, which only needs the Local Network
/// permission and `_inkstead._tcp` in `NSBonjourServices`.
///
/// - Advertising registers a DNS-SD record for the port the core already
///   listens on. `NWListener` can't do that: it always binds a port of its
///   own, and the Noise connection must reach the core's socket. So the record
///   is registered with `DNSServiceRegister`, the API `NWListener.Service`
///   uses underneath.
/// - Browsing uses `NWBrowser` with TXT records. Each service is resolved to
///   an address and port with a UDP `NWConnection`, which resolves without
///   sending anything, so the core sees no stray TCP connection. IPv4 is tried
///   first because it needs no interface scope; IPv6 follows if that fails.
///
/// All state lives on one serial queue; the public methods can be called from
/// any thread.
final class BonjourDiscovery: @unchecked Sendable {
    static let serviceType = "_inkstead._tcp"

    weak var delegate: LanDiscoveryDelegate?

    private let queue = DispatchQueue(label: "org.inkstead.lan", qos: .utility)
    private var registration: DNSServiceRef?
    private var advertisedName: String?
    private var browser: NWBrowser?
    private var wantsBrowsing = false
    /// Results per service name; a service shows up once per interface.
    private var results: [String: Int] = [:]
    private var resolving: [String: NWConnection] = [:]
    /// Services reported to the delegate, with what was reported.
    private var reported: [String: String] = [:]

    init() {}

    deinit {
        browser?.cancel()
        for connection in resolving.values { connection.cancel() }
        if let registration {
            // A ref on a dispatch queue is released on that queue.
            queue.async { DNSServiceRefDeallocate(registration) }
        }
    }

    // MARK: Advertising

    func startAdvertising(serviceName: String, port: UInt16, txt: [String: String]) {
        queue.async { self.register(serviceName: serviceName, port: port, txt: txt) }
    }

    func stopAdvertising() {
        queue.async { self.unregister() }
    }

    private func register(serviceName: String, port: UInt16, txt: [String: String]) {
        unregister()
        let record = Self.txtRecord(txt)
        var ref: DNSServiceRef?
        let error = record.withUnsafeBytes { bytes in
            DNSServiceRegister(
                &ref, 0, 0, serviceName, Self.serviceType, nil, nil,
                port.bigEndian, UInt16(bytes.count), bytes.baseAddress,
                { _, _, _, _, _, _, _ in }, nil
            )
        }
        guard error == DNSServiceErrorType(kDNSServiceErr_NoError), let ref else {
            LanAccess.note(error: error)
            return
        }
        guard DNSServiceSetDispatchQueue(ref, queue) == DNSServiceErrorType(kDNSServiceErr_NoError) else {
            DNSServiceRefDeallocate(ref)
            return
        }
        registration = ref
        advertisedName = serviceName
    }

    private func unregister() {
        if let registration {
            DNSServiceRefDeallocate(registration)
        }
        registration = nil
        advertisedName = nil
    }

    /// DNS-SD TXT record data: each "key=value" pair prefixed by its length.
    /// Pairs longer than 255 bytes can't be encoded and are left out.
    static func txtRecord(_ txt: [String: String]) -> Data {
        var data = Data()
        for key in txt.keys.sorted() {
            let entry = Array("\(key)=\(txt[key] ?? "")".utf8)
            guard !key.isEmpty, entry.count <= 255 else { continue }
            data.append(UInt8(entry.count))
            data.append(contentsOf: entry)
        }
        // An empty TXT record is a single zero byte.
        return data.isEmpty ? Data([0]) : data
    }

    // MARK: Browsing

    func startBrowsing() {
        queue.async {
            self.wantsBrowsing = true
            self.browse()
        }
    }

    func stopBrowsing() {
        queue.async {
            self.wantsBrowsing = false
            self.browser?.cancel()
            self.browser = nil
            for connection in self.resolving.values { connection.cancel() }
            self.resolving = [:]
            self.results = [:]
            self.reported = [:]
        }
    }

    private func browse() {
        guard wantsBrowsing, browser == nil else { return }
        let parameters = NWParameters()
        parameters.includePeerToPeer = false
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: Self.serviceType, domain: nil), using: parameters)
        browser.stateUpdateHandler = { [weak self, weak browser] state in
            guard let self, let browser else { return }
            switch state {
            case .ready:
                LanAccess.note(error: nil)
            case .waiting(let error):
                LanAccess.note(error: error)
            case .failed(let error):
                LanAccess.note(error: error)
                // Start over in a while, for example after the network changed.
                browser.cancel()
                if self.browser === browser { self.browser = nil }
                self.queue.asyncAfter(deadline: .now() + 5) { self.browse() }
            default:
                break
            }
        }
        browser.browseResultsChangedHandler = { [weak self] _, changes in
            self?.apply(changes)
        }
        self.browser = browser
        browser.start(queue: queue)
    }

    private func apply(_ changes: Set<NWBrowser.Result.Change>) {
        for change in changes {
            switch change {
            case .added(let result):
                guard let name = Self.name(of: result), name != advertisedName else { continue }
                results[name, default: 0] += 1
                resolve(result, name: name, preferIPv4: true)
            case .removed(let result):
                guard let name = Self.name(of: result), let count = results[name] else { continue }
                if count > 1 {
                    results[name] = count - 1
                } else {
                    results[name] = nil
                    resolving.removeValue(forKey: name)?.cancel()
                    if reported.removeValue(forKey: name) != nil {
                        delegate?.lanServiceLost(name: name)
                    }
                }
            case .changed(old: _, new: let result, flags: let flags):
                guard let name = Self.name(of: result), name != advertisedName else { continue }
                // A new TXT record (the hourly tag, SYN-09) or another interface.
                if flags.contains(.metadataChanged) || flags.contains(.interfaceAdded) {
                    resolve(result, name: name, preferIPv4: true)
                }
            case .identical:
                break
            @unknown default:
                break
            }
        }
    }

    private static func name(of result: NWBrowser.Result) -> String? {
        if case .service(let name, _, _, _) = result.endpoint { return name }
        return nil
    }

    private static func txt(of result: NWBrowser.Result) -> [String: String] {
        if case .bonjour(let record) = result.metadata { return record.dictionary }
        return [:]
    }

    // MARK: Resolving

    private func resolve(_ result: NWBrowser.Result, name: String, preferIPv4: Bool) {
        resolving.removeValue(forKey: name)?.cancel()
        let txt = Self.txt(of: result)
        let parameters = NWParameters.udp
        parameters.includePeerToPeer = false
        if preferIPv4, let ip = parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options {
            ip.version = .v4
        }
        let connection = NWConnection(to: result.endpoint, using: parameters)
        resolving[name] = connection

        let retry: () -> Void = { [weak self, weak connection] in
            guard let self, let connection, self.resolving[name] === connection else { return }
            self.resolving[name] = nil
            connection.cancel()
            if preferIPv4, self.results[name] != nil {
                self.resolve(result, name: name, preferIPv4: false)
            }
        }

        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self, let connection, self.resolving[name] === connection else { return }
            switch state {
            case .ready:
                if case .hostPort(let host, let port) = connection.currentPath?.remoteEndpoint {
                    self.report(name: name, host: Self.string(host), port: port.rawValue, txt: txt)
                }
                self.resolving[name] = nil
                connection.cancel()
            case .waiting, .failed:
                retry()
            default:
                break
            }
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 5) { retry() }
    }

    private func report(name: String, host: String, port: UInt16, txt: [String: String]) {
        guard results[name] != nil, !host.isEmpty, port != 0 else { return }
        let key = "\(host)|\(port)|\(txt.sorted { $0.key < $1.key })"
        guard reported[name] != key else { return }
        reported[name] = key
        delegate?.lanServiceFound(name: name, host: host, port: port, txt: txt)
    }

    /// An address the core can connect to: "192.168.1.20", or
    /// "fe80::1%en0" for a link-local IPv6 address with its interface.
    static func string(_ host: NWEndpoint.Host) -> String {
        switch host {
        case .ipv4(let address):
            return address.rawValue.map(String.init).joined(separator: ".")
        case .ipv6(let address):
            var bytes = [UInt8](address.rawValue)
            guard bytes.count == 16 else { return "" }
            var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
            let ok = bytes.withUnsafeMutableBytes { raw in
                inet_ntop(AF_INET6, raw.baseAddress, &buffer, socklen_t(buffer.count)) != nil
            }
            guard ok else { return "" }
            let text = String(cString: buffer)
            if address.isLinkLocal, let interface = address.interface?.name {
                return "\(text)%\(interface)"
            }
            return text
        case .name(let name, _):
            return name
        @unknown default:
            return ""
        }
    }
}

/// Whether the system lets the app see the local network. iOS answers with a
/// "policy denied" error until the person allows Local Network for Inkstead;
/// the Same Wi-Fi settings show a hint while that is so.
enum LanAccess {
    static let changed = Notification.Name("org.inkstead.lanAccessChanged")

    private static let lock = NSLock()
    private static var denied = false

    static var isDenied: Bool {
        lock.lock()
        defer { lock.unlock() }
        return denied
    }

    static func note(error: NWError?) {
        if case .dns(let code)? = error {
            note(error: code)
        } else if error == nil {
            set(false)
        }
    }

    static func note(error code: DNSServiceErrorType) {
        if code == DNSServiceErrorType(kDNSServiceErr_PolicyDenied) {
            set(true)
        } else if code == DNSServiceErrorType(kDNSServiceErr_NoError) {
            set(false)
        }
    }

    private static func set(_ value: Bool) {
        lock.lock()
        let changed = denied != value
        denied = value
        lock.unlock()
        if changed {
            NotificationCenter.default.post(name: Self.changed, object: nil)
        }
    }
}
