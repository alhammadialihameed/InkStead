// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Choosing a Goodnotes backup on a WebDAV server: the sign-in, the folders,
/// and the copy the import reads.
@MainActor
final class ServerImportTests: XCTestCase {
    private var root: URL!
    private let account = WebDavCredentials(url: "https://nas.example.org/dav", user: "ali", password: "app")

    override func setUp() async throws {
        TestLanguage.pinEnglish(for: self)
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: root) }

    private struct Refused: LocalizedError { let errorDescription: String? }

    /// A server with `Backup/Loose.goodnotes`, `Backup/Year 2/Cells.goodnotes` and `Empty/`. Files whose name is in
    /// `broken` fail once.
    private final class FakeServer: @unchecked Sendable {
        private let lock = NSLock()
        private var broken: Set<String>
        private(set) var fetched: [String] = []
        /// After a broken file, folders no longer answer either.
        private let goesAway: Bool
        init(broken: Set<String> = [], goesAway: Bool = false) {
            self.broken = broken
            self.goesAway = goesAway
        }

        var files: ServerFiles {
            ServerFiles(
                check: { account in
                    guard account.password == "app" else { throw Refused(errorDescription: "The server refused the user name or app password.") }
                    guard account.url.hasPrefix("https") else { throw StubError.insecureTransport }
                    return account.url + "/"
                },
                folder: { [self] _, path in
                    if goesAway, lock.withLock({ !fetched.isEmpty }) { throw Refused(errorDescription: "The server could not be reached.") }
                    return switch path {
                    case "": [ServerItem(name: "Backup", isFolder: true), ServerItem(name: "Empty", isFolder: true)]
                    case "Backup": [ServerItem(name: "Year 2", isFolder: true), ServerItem(name: "Loose.goodnotes", isFolder: false)]
                    default: []
                    }
                },
                find: { _, path, extensions in
                    path == "Backup" && extensions == ["goodnotes"] ? ["Loose.goodnotes", "Year 2/Cells.goodnotes"] : []
                },
                fetch: { [self] _, _, file, target in
                    let fails = lock.withLock {
                        fetched.append(file)
                        return broken.remove(file) != nil
                    }
                    if fails { throw Refused(errorDescription: "The server could not be reached.") }
                    let url = target.appendingPathComponent(file)
                    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try Data("ink".utf8).write(to: url)
                }
            )
        }
    }

    private func signedIn(_ server: FakeServer = FakeServer(), onReady: @escaping (URL) -> Void = { _ in }) async -> ServerImport {
        let model = ServerImport(files: server.files, extensions: ["goodnotes"], root: root, onReady: onReady)
        model.signIn(account)
        await model.settle()
        return model
    }

    func testAChosenFolderComesOverWithItsFolders() async throws {
        var ready: [URL] = []
        let model = await signedIn { ready.append($0) }
        XCTAssertTrue(model.isSignedIn)
        XCTAssertEqual(model.title, "nas.example.org")
        model.open("Backup")
        await model.settle()
        XCTAssertEqual(model.title, "Backup")
        XCTAssertEqual(model.items.map(\.name), ["Year 2", "Loose.goodnotes"])
        model.choose()
        await model.settle()

        let copy = try XCTUnwrap(ready.first)
        XCTAssertEqual(ready.count, 1)
        XCTAssertEqual(copy.lastPathComponent, "Backup")
        // What the import reads from it: every notebook, in its own folder.
        let found = (FileManager.default.enumerator(at: copy, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? [])
            .filter { $0.pathExtension == "goodnotes" }
        XCTAssertEqual(Set(found.map { ImportRun.subfolder(of: $0, in: copy) }), ["", "Year 2"])
        // Closing keeps what was handed over; removing it leaves nothing.
        model.close()
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy.path))
        ServerImport.remove(copy)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }

    func testARefusedSignInStaysOnTheForm() async {
        let model = ServerImport(files: FakeServer().files, extensions: ["goodnotes"], root: root) { _ in }
        model.signIn(WebDavCredentials(url: account.url, user: "ali", password: "wrong"))
        await model.settle()
        XCTAssertFalse(model.isSignedIn)
        XCTAssertEqual(model.problem, "The server refused the user name or app password.")
        XCTAssertFalse(model.needsHttps)
        model.signIn(WebDavCredentials(url: "http://cloud.example.org", user: "ali", password: "app"))
        await model.settle()
        XCTAssertTrue(model.needsHttps)
    }

    func testAFolderWithoutNotebooksSaysSo() async {
        var ready = false
        let model = await signedIn { _ in ready = true }
        model.open("Empty")
        await model.settle()
        model.choose()
        await model.settle()
        XCTAssertTrue(model.foundNothing)
        XCTAssertFalse(ready)
        model.up()
        await model.settle()
        XCTAssertFalse(model.foundNothing)
        XCTAssertEqual(model.folder, [])
    }

    func testABrokenDownloadGoesOnWhereItStopped() async {
        var ready = 0
        let server = FakeServer(broken: ["Year 2/Cells.goodnotes"])
        let model = await signedIn(server) { _ in ready += 1 }
        model.open("Backup")
        await model.settle()
        model.choose()
        await model.settle()
        XCTAssertEqual(model.problem, "The server could not be reached.")
        XCTAssertEqual(model.missing?.count, 1)
        XCTAssertEqual(ready, 0)
        model.choose()
        await model.settle()
        XCTAssertEqual(ready, 1)
        XCTAssertEqual(server.fetched, ["Loose.goodnotes", "Year 2/Cells.goodnotes", "Year 2/Cells.goodnotes"])
    }

    func testOneFileTheServerWillNotGiveDoesNotStopTheRest() async throws {
        var ready: [URL] = []
        let server = FakeServer(broken: ["Loose.goodnotes"])
        let model = await signedIn(server) { ready.append($0) }
        model.open("Backup")
        await model.settle()
        model.choose()
        await model.settle()
        XCTAssertEqual(server.fetched, ["Loose.goodnotes", "Year 2/Cells.goodnotes"])
        XCTAssertEqual(model.missing?.count, 1)
        XCTAssertEqual(model.missing?.total, 2)
        XCTAssertTrue(ready.isEmpty)
        model.usePartial()
        let copy = try XCTUnwrap(ready.first)
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy.appendingPathComponent("Year 2/Cells.goodnotes").path))
        model.close()
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy.path))
    }

    func testAServerThatHasGoneEndsTheCopy() async {
        let server = FakeServer(broken: ["Loose.goodnotes"], goesAway: true)
        let model = await signedIn(server)
        model.open("Backup")
        await model.settle()
        model.choose()
        await model.settle()
        XCTAssertEqual(server.fetched, ["Loose.goodnotes"])
        XCTAssertEqual(model.missing?.count, 2)
        XCTAssertNil(model.partial)
    }

    func testClosingDuringADownloadLeavesNothing() async throws {
        var ready = false
        let model = await signedIn { _ in ready = true }
        model.open("Backup")
        await model.settle()
        model.choose()
        model.close()
        await model.settle()
        XCTAssertFalse(ready)
        for _ in 0..<50 where FileManager.default.fileExists(atPath: root.path) { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }
}
