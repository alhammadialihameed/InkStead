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
        XCTAssertEqual(CloudConfig.clientID(for: .oneDrive, info: [:]), "")
        XCTAssertEqual(CloudConfig.clientID(for: .oneDrive, info: [CloudConfig.oneDriveClientIDKey: ""]), "")
        XCTAssertEqual(CloudConfig.clientID(for: .oneDrive, info: [CloudConfig.oneDriveClientIDKey: "$(INKSTEAD_ONEDRIVE_CLIENT_ID)"]), "")
        XCTAssertEqual(CloudConfig.clientID(for: .oneDrive, info: [CloudConfig.oneDriveClientIDKey: "${INKSTEAD_ONEDRIVE_CLIENT_ID}"]), "")
        XCTAssertEqual(CloudConfig.redirectURI(for: .oneDrive, info: [:]), "")
        XCTAssertEqual(CloudConfig.redirectURI(for: .oneDrive, info: ["CFBundleIdentifier": "org.inkstead.app"]), "")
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

    func testOneDriveRedirectUsesBundleIdentifierOrOverride() {
        let missingBundle: [String: Any] = [CloudConfig.oneDriveClientIDKey: " 0000-1111 "]
        XCTAssertEqual(CloudConfig.clientID(for: .oneDrive, info: missingBundle), "0000-1111")
        XCTAssertEqual(CloudConfig.redirectURI(for: .oneDrive, info: missingBundle), "")

        let info: [String: Any] = [
            CloudConfig.oneDriveClientIDKey: " 0000-1111 ",
            "CFBundleIdentifier": "org.inkstead.app",
        ]
        XCTAssertEqual(CloudConfig.redirectURI(for: .oneDrive, info: info), "msauth.org.inkstead.app://auth")

        var unexpandedOverride = info
        unexpandedOverride[CloudConfig.oneDriveRedirectKey] = "$(INKSTEAD_ONEDRIVE_REDIRECT_URI)"
        XCTAssertEqual(CloudConfig.redirectURI(for: .oneDrive, info: unexpandedOverride), "msauth.org.inkstead.app://auth")

        var configured = info
        configured[CloudConfig.oneDriveRedirectKey] = " org.inkstead.app://oauth "
        XCTAssertEqual(CloudConfig.redirectURI(for: .oneDrive, info: configured), "org.inkstead.app://oauth")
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

    func testProviderCallbackMatchingWithFakeConfig() {
        let info: [String: Any] = [
            CloudConfig.googleClientIDKey: "123-abc.apps.googleusercontent.com",
            CloudConfig.oneDriveClientIDKey: "0000-1111",
            CloudConfig.dropboxAppKeyKey: "k3y",
            "CFBundleIdentifier": "org.inkstead.app",
        ]
        let googleRedirect = CloudConfig.redirectURI(for: .googleDrive, info: info)
        let oneDriveRedirect = CloudConfig.redirectURI(for: .oneDrive, info: info)
        let dropboxRedirect = CloudConfig.redirectURI(for: .dropbox, info: info)

        XCTAssertEqual(googleRedirect, "com.googleusercontent.apps.123-abc:/oauth2redirect")
        XCTAssertEqual(oneDriveRedirect, "msauth.org.inkstead.app://auth")
        XCTAssertEqual(dropboxRedirect, "db-k3y://oauth")

        // Matching callbacks (including case-insensitive scheme comparison).
        XCTAssertTrue(CloudSignIn.isRedirect(URL(string: "com.googleusercontent.apps.123-abc:/oauth2redirect?code=g1&state=s1")!, for: googleRedirect))
        XCTAssertTrue(CloudSignIn.isRedirect(URL(string: "COM.GOOGLEUSERCONTENT.APPS.123-ABC:/oauth2redirect?code=g1&state=s1")!, for: googleRedirect))
        XCTAssertTrue(CloudSignIn.isRedirect(URL(string: "msauth.org.inkstead.app://auth?code=m1&state=s2")!, for: oneDriveRedirect))
        XCTAssertTrue(CloudSignIn.isRedirect(URL(string: "MSAUTH.ORG.INKSTEAD.APP://auth?code=m1&state=s2")!, for: oneDriveRedirect))
        XCTAssertTrue(CloudSignIn.isRedirect(URL(string: "db-k3y://oauth?code=d1&state=s3")!, for: dropboxRedirect))
        XCTAssertTrue(CloudSignIn.isRedirect(URL(string: "DB-K3Y://oauth?code=d1&state=s3")!, for: dropboxRedirect))

        // Cross-provider schemes and wrong scheme/host URLs are rejected.
        XCTAssertFalse(CloudSignIn.isRedirect(URL(string: "com.googleusercontent.apps.999-zzz:/oauth2redirect?code=g1&state=s1")!, for: googleRedirect))
        XCTAssertFalse(CloudSignIn.isRedirect(URL(string: "https://accounts.google.com/oauth2redirect?code=g1")!, for: googleRedirect))
        XCTAssertFalse(CloudSignIn.isRedirect(URL(string: "msauth.org.inkstead.app://auth?code=g1")!, for: googleRedirect))

        XCTAssertFalse(CloudSignIn.isRedirect(URL(string: "msauth.org.other.app://auth?code=m1&state=s2")!, for: oneDriveRedirect))
        XCTAssertFalse(CloudSignIn.isRedirect(URL(string: "https://login.microsoftonline.com/auth?code=m1")!, for: oneDriveRedirect))
        XCTAssertFalse(CloudSignIn.isRedirect(URL(string: "db-k3y://oauth?code=m1")!, for: oneDriveRedirect))

        XCTAssertFalse(CloudSignIn.isRedirect(URL(string: "db-other://oauth?code=d1&state=s3")!, for: dropboxRedirect))
        XCTAssertFalse(CloudSignIn.isRedirect(URL(string: "https://evil.example/oauth?code=d1")!, for: dropboxRedirect))
        XCTAssertFalse(CloudSignIn.isRedirect(URL(string: "com.googleusercontent.apps.123-abc:/oauth2redirect?code=d1")!, for: dropboxRedirect))

        // Missing or scheme-less redirect URIs never match.
        XCTAssertFalse(CloudSignIn.isRedirect(URL(string: "msauth.org.inkstead.app://auth?code=m1")!, for: ""))
        XCTAssertFalse(CloudSignIn.isRedirect(URL(string: "msauth.org.inkstead.app://auth?code=m1")!, for: "/oauth"))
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

    /// The cloud that is set up counts as the library's cloud before it answers after a launch: Change method shows
    /// it with Disconnect, not "Use your iCloud" again, and the iCloud restart finds it.
    func testCloudsAreTheSetUpOnesAlsoWhileNotConnected() {
        var info = SyncInfo.off
        info.phase = .connecting
        info.configured = [.iCloud, .webDav]
        XCTAssertEqual(info.clouds, [.iCloud])
        XCTAssertEqual(info.ways, [.iCloud, .webDav])
        XCTAssertFalse(info.isDirect)
        XCTAssertNil(info.transportSummary)
    }

    /// The recovery code needs a server to recover from: Same Wi-Fi and cloud
    /// folders keep no copy there, so it is offered only with a server.
    func testTheRecoveryCodeIsOfferedOnlyWithAServer() {
        var info = SyncInfo.off
        info.phase = .offline
        info.server = "lan"
        info.configured = [.lan]
        XCTAssertNil(info.realServer)
        XCTAssertFalse(info.offersRecoveryCode)
        info.server = nil
        info.transports = [.lan]
        XCTAssertFalse(info.offersRecoveryCode)
        info.server = " "
        info.configured = [.lan, .dropbox, .webDav]
        XCTAssertFalse(info.offersRecoveryCode, "cloud folders keep no recovery copy")
        // A server, alone or next to the others, does.
        info.server = "https://sync.example.nl"
        info.transports = [.server, .lan]
        XCTAssertEqual(info.realServer, "https://sync.example.nl")
        XCTAssertTrue(info.offersRecoveryCode)
        // Keys not readable yet (before the first unlock): the code cannot be read either.
        info.secretsUnavailable = true
        XCTAssertFalse(info.offersRecoveryCode)
        info.secretsUnavailable = false
        // Sync off has nothing to offer.
        info.phase = .off
        XCTAssertFalse(info.offersRecoveryCode)
    }

    /// Adding a device needs this device's running sync: not with the keys missing or not readable yet.
    func testAddDeviceNeedsReadableKeys() {
        var info = SyncInfo.off
        XCTAssertFalse(info.canAddDevice)
        info.phase = .online
        XCTAssertTrue(info.canAddDevice)
        info.secretsUnavailable = true
        XCTAssertFalse(info.canAddDevice)
        info.secretsUnavailable = false
        info.secretsMissing = true
        XCTAssertFalse(info.canAddDevice)
    }

    /// With this device's keys gone, the recovery code is the way back only when the library has a server (SYN-08).
    func testMissingKeysRestoreWithTheCodeOnlyWithAServer() {
        var info = SyncInfo.off
        info.phase = .error
        info.secretsMissing = true
        XCTAssertFalse(info.restoresWithRecoveryCode)
        info.server = "lan"
        XCTAssertFalse(info.restoresWithRecoveryCode)
        info.server = "https://sync.example.nl"
        XCTAssertTrue(info.restoresWithRecoveryCode)
    }

    // MARK: Stub

    func testStubLanOnlyKeepsItsWayWithNoDeviceNearby() throws {
        let library = StubLibraryBackend()
        _ = try library.enableLanOnlySync(deviceName: "Test iPhone", platform: "ios")
        library.pauseSync()
        let status = library.syncStatus()
        XCTAssertTrue(status.isEnabled)
        XCTAssertTrue(status.transports.isEmpty)
        XCTAssertEqual(status.configured, [.lan])
        XCTAssertEqual(status.ways, [.lan])
    }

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
