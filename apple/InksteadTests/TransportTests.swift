// SPDX-License-Identifier: GPL-3.0-or-later

import Network
import XCTest
@testable import Inkstead

/// Same Wi-Fi and own cloud without a network: OAuth settings from the
/// build, the Bonjour TXT encoding and addresses, the status summary, and
/// the stub's fake LAN peer and cloud sign-in.
final class TransportTests: XCTestCase {
    private var savedLanPreference: Any?

    override func setUp() {
        super.setUp()
        savedLanPreference = UserDefaults.standard.object(forKey: LanPreference.key)
        UserDefaults.standard.removeObject(forKey: LanPreference.key)
    }

    override func tearDown() {
        if let savedLanPreference {
            UserDefaults.standard.set(savedLanPreference, forKey: LanPreference.key)
        } else {
            UserDefaults.standard.removeObject(forKey: LanPreference.key)
        }
        super.tearDown()
    }

    // MARK: Build config

    func testEmptyOrUnexpandedClientIDMeansNotConfigured() {
        XCTAssertEqual(CloudConfig.clientID(for: .googleDrive, info: [:]), "")
        XCTAssertEqual(CloudConfig.clientID(for: .googleDrive, info: [CloudConfig.googleClientIDKey: ""]), "")
        XCTAssertEqual(CloudConfig.clientID(for: .dropbox, info: [CloudConfig.dropboxAppKeyKey: "$(INKSTEAD_DROPBOX_APP_KEY)"]), "")
        XCTAssertEqual(CloudConfig.clientID(for: .dropbox, info: [CloudConfig.dropboxAppKeyKey: "${INKSTEAD_DROPBOX_APP_KEY}"]), "")
        XCTAssertEqual(CloudConfig.redirectURI(for: .dropbox, info: [:]), "")
    }

    func testGoogleRedirectIsTheReversedClientID() {
        let info: [String: Any] = [CloudConfig.googleClientIDKey: " 123-abc.apps.googleusercontent.com "]
        XCTAssertEqual(CloudConfig.clientID(for: .googleDrive, info: info), "123-abc.apps.googleusercontent.com")
        XCTAssertEqual(
            CloudConfig.redirectURI(for: .googleDrive, info: info),
            "com.googleusercontent.apps.123-abc:/oauth2redirect"
        )
        XCTAssertEqual(CloudConfig.googleRedirect(forClientID: "not-a-google-id"), "")
    }

    func testConfiguredRedirectWins() {
        let info: [String: Any] = [
            CloudConfig.dropboxAppKeyKey: "k3y",
            CloudConfig.dropboxRedirectKey: "org.inkstead.app:/oauth",
        ]
        XCTAssertEqual(CloudConfig.redirectURI(for: .dropbox, info: info), "org.inkstead.app:/oauth")
        XCTAssertEqual(CloudConfig.redirectURI(for: .dropbox, info: [CloudConfig.dropboxAppKeyKey: "k3y"]), "db-k3y://oauth")
    }

    func testRedirectCheckComparesTheScheme() {
        let redirect = "db-k3y://oauth"
        XCTAssertTrue(CloudSignIn.isRedirect(URL(string: "db-k3y://oauth?code=1&state=2")!, for: redirect))
        XCTAssertFalse(CloudSignIn.isRedirect(URL(string: "https://example.org/?code=1")!, for: redirect))
    }

    // MARK: Bonjour

    func testTXTRecordIsLengthPrefixedAndSorted() {
        let data = BonjourDiscovery.txtRecord(["v": "1", "h": "abcd"])
        XCTAssertEqual(Array(data), [6] + Array("h=abcd".utf8) + [3] + Array("v=1".utf8))
        XCTAssertEqual(Array(BonjourDiscovery.txtRecord([:])), [0])
        let long = String(repeating: "x", count: 300)
        XCTAssertEqual(Array(BonjourDiscovery.txtRecord(["k": long])), [0])
    }

    func testAddressesAreWrittenForTheCore() {
        XCTAssertEqual(BonjourDiscovery.string(.ipv4(IPv4Address("192.168.1.20")!)), "192.168.1.20")
        XCTAssertEqual(BonjourDiscovery.string(.ipv6(IPv6Address("2001:db8::1")!)), "2001:db8::1")
        XCTAssertEqual(BonjourDiscovery.string(.name("ipad.local", nil)), "ipad.local")
    }

    // MARK: Status

    func testTransportSummaryUsesAFixedOrder() {
        var info = SyncInfo.off
        XCTAssertNil(info.transportSummary)
        info.transports = [.dropbox, .lan]
        XCTAssertEqual(info.clouds, [.dropbox])
        XCTAssertTrue(info.isDirect)
        XCTAssertEqual(info.transportSummary, "\(SyncTransport.lan.label) · Dropbox")
    }

    // MARK: Stub

    func testStubLanOnlyShowsOnePeer() throws {
        let library = StubLibraryBackend()
        let status = try library.enableLanOnlySync(deviceName: "Test iPad", platform: "ipados")
        XCTAssertTrue(status.isEnabled)
        XCTAssertNil(status.server)
        XCTAssertEqual(status.transports, [.lan])
        XCTAssertEqual(status.lanPeers, 1)
        XCTAssertEqual(library.lanPeers().map(\.name), [StubLibraryBackend.fakeLanPeer.name])

        library.setLanEnabled(false)
        XCTAssertFalse(library.isLanEnabled())
        XCTAssertFalse(LanPreference.isEnabled)
        XCTAssertTrue(library.lanPeers().isEmpty)
        XCTAssertEqual(library.syncStatus().lanPeers, 0)

        // A pairing offer works without a server.
        XCTAssertTrue(try library.pairingOffer().qrPayload.contains("s=lan"))
    }

    func testStubCloudSignInTurnsOnSyncThroughTheProvider() throws {
        let library = StubLibraryBackend()
        library.setLanEnabled(false)
        let request = try library.cloudAuthStart(.dropbox, clientID: "k3y", redirectURI: "db-k3y://oauth")
        XCTAssertEqual(request.url.scheme, "db-k3y")
        let status = try library.cloudAuthFinish(redirectURL: request.url.absoluteString)
        XCTAssertTrue(status.isEnabled)
        XCTAssertEqual(status.clouds, [.dropbox])
        XCTAssertFalse(try library.recoveryCode().isEmpty)

        // The same redirect can't be used twice.
        XCTAssertThrowsError(try library.cloudAuthFinish(redirectURL: request.url.absoluteString))

        try library.disableCloudSync(.dropbox)
        XCTAssertFalse(library.syncStatus().isEnabled)
    }

    func testStubCloudNextToServerKeepsBoth() throws {
        let library = StubLibraryBackend()
        library.setLanEnabled(false)
        _ = try library.enableSync(serverURL: "https://sync.example.org", deviceName: "Test iPad", platform: "ipados")
        let request = try library.cloudAuthStart(.googleDrive, clientID: "1.apps.googleusercontent.com", redirectURI: "com.googleusercontent.apps.1:/oauth2redirect")
        let status = try library.cloudAuthFinish(redirectURL: request.url.absoluteString)
        XCTAssertEqual(status.transports, [.server, .googleDrive])

        try library.disableCloudSync(.googleDrive)
        let after = library.syncStatus()
        XCTAssertTrue(after.isEnabled)
        XCTAssertEqual(after.transports, [.server])
    }

    func testStubCloudSignInNeedsAClientID() {
        let library = StubLibraryBackend()
        XCTAssertThrowsError(try library.cloudAuthStart(.googleDrive, clientID: "", redirectURI: "x:/y"))
    }

    // MARK: Same Wi-Fi list

    func testOnlyConnectedDevicesAreNearby() {
        let list = [
            LanDevice(id: "a", name: "iPhone 16", connected: true),
            LanDevice(id: "b", name: "Android Tablet", connected: false),
            LanDevice(id: "c", name: "Android Tablet M3", connected: true),
        ]
        XCTAssertEqual(LanDevice.nearby(list).map(\.name), ["Android Tablet M3", "iPhone 16"])
        XCTAssertTrue(LanDevice.nearby([LanDevice(id: "b", name: "Old", connected: false)]).isEmpty)
    }
}
