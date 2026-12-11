// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// OneDrive as a cloud choice and backups to WebDAV (M8), without a network:
/// the build settings, the summary texts, the Keychain entry and the stub's
/// fake server.
final class BackupTests: XCTestCase {
    override func setUp() {
        super.setUp()
        StubBackupState.shared.reset()
    }

    override func tearDown() {
        StubBackupState.shared.reset()
        super.tearDown()
    }

    // MARK: OneDrive

    func testOneDriveIsBetweenGoogleDriveAndDropbox() {
        XCTAssertEqual(CloudService.allCases, [.iCloud, .googleDrive, .oneDrive, .dropbox])
        XCTAssertEqual(CloudService.oneDrive.name, "OneDrive")
        XCTAssertEqual(CloudService.oneDrive.transport, .oneDrive)
        XCTAssertEqual(SyncTransport.oneDrive.cloud, .oneDrive)
        XCTAssertEqual(CloudService.oneDrive.folderPath, "OneDrive › Apps › Inkstead")
    }

    func testOneDriveRedirectIsMicrosoftsFormForTheBundle() {
        XCTAssertEqual(CloudConfig.clientID(for: .oneDrive, info: [CloudConfig.oneDriveClientIDKey: "$(INKSTEAD_ONEDRIVE_CLIENT_ID)"]), "")
        XCTAssertEqual(CloudConfig.redirectURI(for: .oneDrive, info: ["CFBundleIdentifier": "org.inkstead.app"]), "")
        let info: [String: Any] = [CloudConfig.oneDriveClientIDKey: "0000-1111", "CFBundleIdentifier": "org.inkstead.app"]
        XCTAssertEqual(CloudConfig.clientID(for: .oneDrive, info: info), "0000-1111")
        XCTAssertEqual(CloudConfig.redirectURI(for: .oneDrive, info: info), "msauth.org.inkstead.app://auth")
        var configured = info
        configured[CloudConfig.oneDriveRedirectKey] = "org.inkstead.app:/oauth"
        XCTAssertEqual(CloudConfig.redirectURI(for: .oneDrive, info: configured), "org.inkstead.app:/oauth")
    }

    func testStubSignsInToOneDrive() throws {
        let library = StubLibraryBackend()
        library.setLanEnabled(false)
        let request = try library.cloudAuthStart(.oneDrive, clientID: "id", redirectURI: "msauth.org.inkstead.app://auth")
        let status = try library.cloudAuthFinish(redirectURL: request.url.absoluteString)
        XCTAssertEqual(status.clouds, [.oneDrive])
        XCTAssertEqual(status.transportSummary, "OneDrive")
        try library.disableCloudSync(.oneDrive)
    }

    // MARK: Backup

    func testSummaryShowsHostAndUser() {
        let config = BackupConfig(url: "https://cloud.example.org/remote.php/dav/files/ali/", user: "ali")
        XCTAssertTrue(config.isSetUp)
        XCTAssertEqual(config.summary, "cloud.example.org · ali")
        XCTAssertFalse(BackupConfig().isSetUp)
    }

    func testPasswordStaysInTheKeychain() throws {
        try XCTSkipUnless(KeychainHost.hasEntitlement, KeychainHost.skipReason)
        let config = BackupConfig(url: "https://test.invalid/dav/", user: "backup-tests")
        BackupPassword.set(nil, for: config)
        XCTAssertNil(BackupPassword.password(for: config))
        XCTAssertTrue(BackupPassword.set("app-pass-1", for: config))
        XCTAssertEqual(BackupPassword.password(for: config), "app-pass-1")
        // Another user on the same server is another entry.
        XCTAssertNil(BackupPassword.password(for: BackupConfig(url: config.url, user: "someone")))
        BackupPassword.set(nil, for: config)
        XCTAssertNil(BackupPassword.password(for: config))
        // Nothing to read without a server.
        XCTAssertNil(BackupPassword.password(for: BackupConfig()))
    }

    func testStubConnectBackUpAndList() throws {
        let library = StubLibraryBackend()
        XCTAssertFalse(library.backupConfig().isSetUp)
        XCTAssertFalse(library.isBackupDue())
        XCTAssertThrowsError(try library.connectBackup(url: "cloud.example.org", user: "ali", password: "wrong"))

        let config = try library.connectBackup(url: "cloud.example.org", user: "ali", password: "secret")
        XCTAssertEqual(config.url, "https://cloud.example.org/")
        XCTAssertEqual(config.frequency, .daily)
        XCTAssertNil(config.lastBackup)
        XCTAssertTrue(library.isBackupDue())

        let item = try library.backUpNow(password: "secret")
        XCTAssertNotNil(library.backupConfig().lastBackup)
        XCTAssertFalse(library.isBackupDue())
        let list = try library.listBackups(password: "secret")
        XCTAssertEqual(list.first, item)
        XCTAssertEqual(list.map(\.created), list.map(\.created).sorted(by: >))

        XCTAssertThrowsError(try library.backUpNow(password: "wrong"))
        XCTAssertFalse(library.backupConfig().lastError.isEmpty)

        try library.setBackupFrequency(.off)
        XCTAssertEqual(library.backupConfig().frequency, .off)
        try library.disconnectBackup()
        XCTAssertFalse(library.backupConfig().isSetUp)
    }

    func testStubEncryptedBackupNeedsThePassword() throws {
        StubEncryptionState.shared.reset()
        defer { StubEncryptionState.shared.reset() }
        let library = StubLibraryBackend()
        _ = try library.connectBackup(url: "cloud.example.org", user: "ali", password: "secret")
        // Not before a password for encrypted notes is chosen.
        XCTAssertThrowsError(try library.setBackupEncryption(true))
        XCTAssertFalse(library.backupConfig().encrypt)
        let code = try XCTUnwrap(library.setUpEncryption(password: "violet cormorant sings", recoveryCode: true))
        try library.setBackupEncryption(true)
        XCTAssertTrue(library.backupConfig().encrypt)

        let item = try library.backUpNow(password: "secret")
        XCTAssertTrue(item.encrypted)
        XCTAssertTrue(item.name.hasSuffix(".zip.age"))
        XCTAssertEqual(try library.listBackups(password: "secret").first?.encrypted, true)
        XCTAssertThrowsError(try library.checkBackupPassword(name: item.name, backupPassword: "nope"))
        XCTAssertThrowsError(try library.checkBackupPassword(name: item.name, backupPassword: nil))
        XCTAssertNoThrow(try library.checkBackupPassword(name: item.name, backupPassword: "violet cormorant sings"))
        XCTAssertNoThrow(try library.checkBackupPassword(name: item.name, backupPassword: code.lowercased()))
        // Older backups need nothing.
        XCTAssertNoThrow(try library.checkBackupPassword(name: "Inkstead-My notes-earlier-1.zip", backupPassword: nil))
        XCTAssertEqual(EncryptionFailure(StubEncryptionError.wrongPassword).message.isEmpty, false)

        try library.setBackupEncryption(false)
        XCTAssertFalse(try library.backUpNow(password: "secret").encrypted)
    }

    func testFrequencyTitles() {
        XCTAssertEqual(BackupFrequency.allCases, [.off, .daily, .weekly])
        XCTAssertFalse(BackupFrequency.weekly.title.isEmpty)
    }
}
