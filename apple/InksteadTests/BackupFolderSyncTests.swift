// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead
#if canImport(InksteadCore)
import InksteadCore
#endif

/// SYN-19 on the iPad: backups to a folder, Nextcloud Login Flow v2 and
/// folder sync over WebDAV, with the stub, pretend Nextcloud steps, and the
/// real core when it is linked.
final class BackupFolderSyncTests: XCTestCase {
    override func setUp() {
        super.setUp()
        StubBackupState.shared.reset()
    }

    override func tearDown() {
        StubBackupState.shared.reset()
        super.tearDown()
    }

    // MARK: A folder

    func testFolderConfigNeedsNoPassword() {
        let folder = BackupConfig(folder: "/private/var/mobile/Backups", folderLabel: "iCloud Drive")
        XCTAssertTrue(folder.isSetUp)
        XCTAssertTrue(folder.isFolder)
        XCTAssertEqual(folder.summary, "iCloud Drive")
        XCTAssertEqual(BackupPassword.password(for: folder), "")
        XCTAssertEqual(BackupConfig(folder: "/a/Backups").summary, "Backups")
        // A server wins over a folder.
        XCTAssertFalse(BackupConfig(url: "https://x.org/", user: "ali", folder: "/a").isFolder)
        XCTAssertNil(BackupPassword.password(for: BackupConfig()))
    }

    func testStubBacksUpToAFolder() throws {
        let library = StubLibraryBackend()
        XCTAssertThrowsError(try library.chooseBackupFolder(path: "/var/readonly/Backups", label: "x"))
        let config = try library.chooseBackupFolder(path: "/var/mobile/Backups", label: "Backups")
        XCTAssertTrue(config.isFolder)
        XCTAssertTrue(library.isBackupDue())
        let item = try library.backUpNow(password: "")
        XCTAssertTrue(item.name.hasPrefix("Inkstead-"))
        XCTAssertFalse(library.isBackupDue())
        XCTAssertEqual(try library.listBackups(password: "").first?.name, item.name)
        // A server replaces the folder.
        let server = try library.connectBackup(url: "cloud.example.org", user: "ali", password: "abcd")
        XCTAssertFalse(server.isFolder)
    }

    // MARK: Nextcloud Login Flow v2

    @MainActor
    func testNextcloudPollsUntilAccessIsGranted() async {
        let polls = Counter()
        let opened = Counter()
        let flow = NextcloudSignIn(
            begin: { _ in Self.step },
            poll: { _ in
                polls.add() >= 2 ? WebDavCredentials(url: "https://x.org/remote.php/dav/files/ali/", user: "ali", password: "app") : nil
            },
            open: { url in
                opened.remember(url)
                return true
            }
        )
        XCTAssertTrue(NextcloudSignIn.canStart("cloud.example.org"))
        XCTAssertFalse(NextcloudSignIn.canStart("nas"))
        let start = Date()
        await flow.start(server: " cloud.example.org ", now: start)
        XCTAssertEqual(flow.phase, .browser)
        XCTAssertEqual(opened.urls, [Self.step.loginURL])
        let first = await flow.tick(now: start.addingTimeInterval(3))
        XCTAssertFalse(first)
        XCTAssertEqual(flow.phase, .browser)
        let second = await flow.tick(now: start.addingTimeInterval(6))
        XCTAssertTrue(second)
        XCTAssertEqual(flow.take()?.password, "app")
        // Handed over once.
        XCTAssertNil(flow.take())
        XCTAssertEqual(flow.phase, .idle)
    }

    @MainActor
    func testNextcloudStopsAfterTwentyMinutesOrCancel() async {
        let flow = NextcloudSignIn(begin: { _ in Self.step }, poll: { _ in nil }, open: { _ in true })
        let start = Date()
        await flow.start(server: "cloud.example.org", now: start)
        let late = await flow.tick(now: start.addingTimeInterval(NextcloudSignIn.timeout))
        XCTAssertFalse(late)
        guard case .failed = flow.phase else { return XCTFail("\(flow.phase)") }

        let again = NextcloudSignIn(begin: { _ in Self.step },
                                    poll: { _ in WebDavCredentials(url: "u", user: "a", password: "p") }, open: { _ in true })
        await again.start(server: "cloud.example.org")
        again.cancel()
        let dropped = await again.tick()
        XCTAssertFalse(dropped)
        XCTAssertNil(again.take())

        let noBrowser = NextcloudSignIn(begin: { _ in Self.step }, poll: { _ in nil }, open: { _ in false })
        await noBrowser.start(server: "cloud.example.org")
        guard case .failed = noBrowser.phase else { return XCTFail("\(noBrowser.phase)") }
    }

    func testStubNextcloudGrantsOnTheSecondPoll() throws {
        #if !canImport(InksteadCore)
        let step = try CoreBridge.nextcloudLoginStart(server: "https://cloud.example.org/")
        XCTAssertNil(try CoreBridge.nextcloudLoginPoll(step))
        let creds = try XCTUnwrap(try CoreBridge.nextcloudLoginPoll(step))
        XCTAssertEqual(creds.url, "https://cloud.example.org/remote.php/dav/files/ali/")
        #endif
    }

    // MARK: Folder sync over WebDAV

    func testStubSyncsThroughWebDav() throws {
        let library = StubLibraryBackend()
        library.setLanEnabled(false)
        XCTAssertThrowsError(try library.enableWebDavSync(WebDavCredentials(url: "https://x.org/", user: "ali", password: "wrong")))
        let status = try library.enableWebDavSync(WebDavCredentials(url: "https://x.org/dav/", user: "ali", password: "app"))
        XCTAssertTrue(status.transports.contains(.webDav))
        XCTAssertEqual(status.transportSummary, "WebDAV")
        XCTAssertEqual(library.webDavSyncAccount()?.user, "ali")
        XCTAssertNil(SyncTransport.webDav.cloud)
        try library.disableWebDavSync()
        XCTAssertNil(library.webDavSyncAccount())
    }

    /// #877: plain http:// only to a server on the person's own network; the
    /// refusal is known by its kind, so the form can offer "Edit address".
    func testStubRefusesPlainHttpOutsideTheHomeNetwork() throws {
        let library = StubLibraryBackend()
        library.setLanEnabled(false)
        XCTAssertThrowsError(try library.enableWebDavSync(WebDavCredentials(url: "http://cloud.example.org/dav/", user: "ali", password: "app"))) {
            XCTAssertTrue($0.needsHttps)
        }
        XCTAssertNil(library.webDavSyncAccount())
        XCTAssertThrowsError(try library.enableWebDavSync(WebDavCredentials(url: "https://x.org/", user: "ali", password: "wrong"))) {
            XCTAssertFalse($0.needsHttps)
        }
        XCTAssertFalse(StubError.invalid("Use an https:// address.").needsHttps, "never matched on the text")
        _ = try library.enableWebDavSync(WebDavCredentials(url: "http://nas.local/dav/", user: "ali", password: "app"))
        XCTAssertEqual(library.webDavSyncAccount()?.url, "http://nas.local/dav/")
        XCTAssertFalse(library.webDavNeedsHttps())
    }

    /// The running sync stopped on plain http: "Edit address" shows until the
    /// sync is set up again or turned off.
    func testTheRunningSyncSaysWhenItNeedsHttps() throws {
        let library = StubLibraryBackend()
        library.setLanEnabled(false)
        XCTAssertFalse(library.webDavNeedsHttps())
        _ = try library.enableWebDavSync(WebDavCredentials(url: "http://192.168.1.4/dav/", user: "ali", password: "app"))
        locked { library.syncState.webDavNeedsHttps = true }
        XCTAssertTrue(library.webDavNeedsHttps())
        _ = try library.enableWebDavSync(WebDavCredentials(url: "https://x.org/dav/", user: "ali", password: "app"))
        XCTAssertFalse(library.webDavNeedsHttps())
        locked { library.syncState.webDavNeedsHttps = true }
        try library.disableWebDavSync()
        XCTAssertFalse(library.webDavNeedsHttps())
    }

    /// Setup: the store keeps whether the latest refusal was for plain http,
    /// and a later attempt clears it.
    @MainActor
    func testSetupRefusedForPlainHttpOffersEditAddress() async {
        let backend = StubLibraryBackend()
        backend.setLanEnabled(false)
        let store = LibraryStore(backend: backend)
        let refused = await store.connectWebDav(WebDavCredentials(url: "http://cloud.example.org/dav/", user: "ali", password: "app"))
        XCTAssertEqual(refused, .failed)
        XCTAssertTrue(store.webDavSetupNeedsHttps)
        XCTAssertNotNil(store.errorMessage)
        let wrong = await store.connectWebDav(WebDavCredentials(url: "https://cloud.example.org/dav/", user: "ali", password: "wrong"))
        XCTAssertEqual(wrong, .failed)
        XCTAssertFalse(store.webDavSetupNeedsHttps)
        let done = await store.connectWebDav(WebDavCredentials(url: "https://cloud.example.org/dav/", user: "ali", password: "app"))
        // No recovery code: a folder keeps no copy to recover from (SYN-08).
        XCTAssertEqual(done, .done(recoveryCode: nil))
        XCTAssertFalse(store.webDavSetupNeedsHttps)
    }

    #if canImport(InksteadCore)
    func testTheCoresInsecureTransportErrorNeedsHttps() {
        XCTAssertTrue(InksteadError.InsecureTransport(detail: "x").needsHttps)
        XCTAssertFalse(InksteadError.InvalidArgument(detail: "Use an https:// address.").needsHttps)
    }
    #endif

    #if canImport(InksteadCore)
    /// The core makes the backup in the folder, lists it and restores it as
    /// a new library; a folder inside the library is refused.
    func testCoreBacksUpToAFolderAndRestores() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-backup-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let root = folder.appendingPathComponent("Library", isDirectory: true)
        let library = try CoreBridge.openLibrary(path: root.path(percentEncoded: false))
        _ = try library.createNote(in: "", title: "Cells")
        XCTAssertThrowsError(try library.chooseBackupFolder(path: root.appendingPathComponent("Backups").path(percentEncoded: false), label: "x"))
        let backups = folder.appendingPathComponent("Backups", isDirectory: true)
        let config = try library.chooseBackupFolder(path: backups.path(percentEncoded: false), label: "Backups")
        XCTAssertTrue(config.isFolder)
        XCTAssertEqual(config.summary, "Backups")
        XCTAssertTrue(library.isBackupDue())
        let item = try library.backUpNow(password: "")
        XCTAssertTrue(FileManager.default.fileExists(atPath: backups.appendingPathComponent(item.name).path(percentEncoded: false)))
        XCTAssertFalse(library.isBackupDue())
        XCTAssertEqual(try library.listBackups(password: "").map(\.name), [item.name])
        let restored = folder.appendingPathComponent("Restored", isDirectory: true)
        _ = try CoreBridge.restoreBackup(library.backupConfig(), password: "", name: item.name, backupPassword: nil,
                                         path: restored.path(percentEncoded: false))
        XCTAssertTrue(FileManager.default.fileExists(atPath: restored.appendingPathComponent("Cells.md").path(percentEncoded: false)))
    }
    #endif

    private static let step = NextcloudSignInStep(
        loginURL: URL(string: "https://cloud.example.org/index.php/login/v2/flow/abc")!,
        endpoint: "https://cloud.example.org/index.php/login/v2/poll", token: "tok")
}

/// A count that pretend steps can bump from any thread.
private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    private(set) var urls: [URL] = []

    func remember(_ url: URL) {
        lock.lock()
        urls.append(url)
        lock.unlock()
    }

    func add() -> Int {
        lock.lock()
        defer { lock.unlock() }
        n += 1
        return n
    }
}
