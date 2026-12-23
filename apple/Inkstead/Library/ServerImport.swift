// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation

enum ServerImportStrings {
    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: "ServerImport")
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, arguments: arguments)
    }
}

/// A folder or file on a WebDAV server.
struct ServerItem: Equatable, Sendable, Identifiable {
    let name: String
    let isFolder: Bool
    var id: String { name }
}

/// Reading a WebDAV server for an import. The calls wait for the network:
/// never on the main thread. `CoreBridge.serverFiles` has the core's.
struct ServerFiles: Sendable {
    /// Checks the sign-in; the address of the folder that answered.
    var check: @Sendable (WebDavCredentials) throws -> String
    /// What is in the folder ("" for the top), folders first.
    var folder: @Sendable (WebDavCredentials, String) throws -> [ServerItem]
    /// The paths below the folder of every file with one of the extensions.
    var find: @Sendable (WebDavCredentials, String, [String]) throws -> [String]
    /// Copies the file at that path below the folder into the directory, in
    /// the same folders.
    var fetch: @Sendable (WebDavCredentials, String, String, URL) throws -> Void
}

/// Choosing another app's backup on a WebDAV server: sign in, go to the
/// folder, and its note files are copied to this device, where the import
/// reads them like a picked folder. The account is kept in memory only,
/// until this is closed.
@MainActor
@Observable
final class ServerImport {
    enum Work: Equatable {
        case signIn, folder, search
        case download(done: Int, total: Int)
    }

    /// What runs now; nil when the person can act.
    private(set) var work: Work?
    private(set) var isSignedIn = false
    /// The open folder, from the top.
    private(set) var folder: [String] = []
    private(set) var items: [ServerItem] = []
    private(set) var problem: String?
    /// The core refused a plain http:// address (#877).
    private(set) var needsHttps = false
    /// The chosen folder has no note files of the app.
    private(set) var foundNothing = false
    /// How many of the note files could not be copied, when some could not;
    /// `problem` says why.
    private(set) var missing: (count: Int, total: Int)?
    /// What did come over while others are `missing`; nil when nothing did.
    private(set) var partial: URL?

    @ObservationIgnored private let files: ServerFiles
    @ObservationIgnored private let extensions: [String]
    @ObservationIgnored private let root: URL
    @ObservationIgnored private let onReady: (URL) -> Void
    @ObservationIgnored private var account: WebDavCredentials?
    @ObservationIgnored private var task: Task<Void, Never>?
    /// The copy under way, kept after a failure so the next try goes on
    /// where it stopped.
    @ObservationIgnored private var copy: (folder: [String], url: URL)?
    @ObservationIgnored private var isClosed = false

    /// Where the copies are made, each in a folder of its own.
    nonisolated static let copies = FileManager.default.temporaryDirectory.appendingPathComponent("ServerImport", isDirectory: true)

    /// Removes what a stopped app left behind, once, before the first copy.
    nonisolated private static let sweep: Void = { try? FileManager.default.removeItem(at: copies) }()

    init(files: ServerFiles, extensions: [String], root: URL? = nil, onReady: @escaping (URL) -> Void) {
        self.files = files
        self.extensions = extensions
        if root == nil { Self.sweep }
        self.root = root ?? Self.copies.appendingPathComponent(UUID().uuidString, isDirectory: true)
        self.onReady = onReady
    }

    /// Removes a copy that was handed over, after the import.
    nonisolated static func remove(_ copy: URL) {
        try? FileManager.default.removeItem(at: copy.deletingLastPathComponent())
    }

    /// The server's name, for the top folder.
    var host: String { account.flatMap { URL(string: $0.url)?.host() } ?? "" }

    var title: String { folder.last ?? host }

    func signIn(_ credentials: WebDavCredentials) {
        start(.signIn) { [files] in
            var checked = credentials
            checked.url = try await Self.run { try files.check(credentials) }
            let account = checked
            let top = try await Self.run { try files.folder(account, "") }
            guard !self.isClosed else { return }
            self.account = account
            self.items = top
            self.folder = []
            self.isSignedIn = true
        }
    }

    func open(_ name: String) { go(to: folder + [name]) }

    func up() {
        if !folder.isEmpty { go(to: folder.dropLast()) }
    }

    private func go(to target: [String]) {
        guard let account else { return }
        start(.folder) { [files] in
            let path = target.joined(separator: "/")
            self.items = try await Self.run { try files.folder(account, path) }
            self.folder = target
        }
    }

    /// Copies the note files of the open folder and hands them over.
    func choose() {
        guard let account else { return }
        start(.search) { [files, extensions, root] in
            let from = self.folder
            let path = from.joined(separator: "/")
            let found = try await Self.run { try files.find(account, path, extensions) }
            guard !self.isClosed else { return }
            guard !found.isEmpty else {
                self.foundNothing = true
                return
            }
            let url: URL
            if let copy = self.copy, copy.folder == from {
                url = copy.url
            } else {
                let name = self.title.isEmpty ? "WebDAV" : self.title
                url = root.appendingPathComponent(name, isDirectory: true)
                try await Self.run {
                    try? FileManager.default.removeItem(at: root)
                    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                }
                self.copy = (from, url)
            }
            var copied = 0
            for (index, file) in found.enumerated() {
                guard !self.isClosed else { return }
                self.work = .download(done: index, total: found.count)
                do {
                    try await Self.run {
                        // A file has its name only when all of it is there.
                        guard !FileManager.default.fileExists(atPath: url.appendingPathComponent(file).path(percentEncoded: false)) else { return }
                        try files.fetch(account, path, file, url)
                    }
                    copied += 1
                } catch {
                    guard !self.isClosed else { return }
                    if self.problem == nil { self.problem = error.userMessage }
                    // One file the server will not give is passed over; a
                    // server that has gone ends the copy.
                    guard (try? await Self.run { try files.folder(account, path) }) != nil else { break }
                }
            }
            guard !self.isClosed else { return }
            if copied == found.count {
                self.handOver(url)
            } else {
                self.missing = (found.count - copied, found.count)
                self.partial = copied > 0 ? url : nil
            }
        }
    }

    /// Hands over what did come over, without the `missing` files.
    func usePartial() {
        guard work == nil, !isClosed, let partial else { return }
        handOver(partial)
    }

    private func handOver(_ url: URL) {
        copy = nil
        onReady(url)
    }

    /// Stops and forgets the account; a copy that was not handed over is
    /// removed.
    func close() {
        isClosed = true
        account = nil
        // A download still running ends first, so it leaves nothing behind.
        if work == nil { removeUnused() }
    }

    private func removeUnused() {
        guard copy != nil else { return }
        copy = nil
        Task.detached(priority: .utility) { [root] in try? FileManager.default.removeItem(at: root) }
    }

    private func start(_ kind: Work, _ body: @escaping @MainActor () async throws -> Void) {
        guard work == nil, !isClosed else { return }
        work = kind
        problem = nil
        needsHttps = false
        foundNothing = false
        missing = nil
        partial = nil
        task = Task {
            do {
                try await body()
            } catch {
                needsHttps = error.needsHttps
                problem = error.userMessage
            }
            work = nil
            if isClosed { removeUnused() }
        }
    }

    /// Waits for the running step; for tests.
    func settle() async { await task?.value }

    nonisolated private static func run<T: Sendable>(_ body: @escaping @Sendable () throws -> T) async throws -> T {
        try await Task.detached(priority: .userInitiated, operation: body).value
    }
}
