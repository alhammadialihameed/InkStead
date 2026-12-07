// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// A collaboration screen over the library.
enum CollabSheet: Identifiable, Equatable {
    /// People, invites and requests of the open library.
    case share
    /// Joining through a link, prefilled when it came from outside.
    case join(link: String?)
    /// Making a shared library of a folder or note.
    case shareItem(LibraryEntry)
    /// This device's library and the ones shared with it.
    case libraries

    var id: String {
        switch self {
        case .share: "share"
        case .join: "join"
        case .shareItem(let e): "shareItem:\(e.path)"
        case .libraries: "libraries"
        }
    }
}

extension LibraryStore {
    nonisolated private static let openSharedKey = "collab.openSharedLibrary"

    /// The folder name (under `CoreBridge.sharedLibrariesURL`) of the shared
    /// library that is open, or nil for this device's own library.
    nonisolated static var openSharedFolder: String? {
        get { ProtectedSettings.string(openSharedKey) }
        set { UserDefaults.standard.set(newValue, forKey: openSharedKey) }
    }

    /// The library to open: a shared one when it was open last, else the
    /// person's own (on this iPad or in a picked folder).
    nonisolated static var openLibraryURL: URL {
        if let folder = openSharedFolder {
            let url = CoreBridge.sharedLibrariesURL.appendingPathComponent(folder, isDirectory: true)
            if FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) { return url }
            openSharedFolder = nil
        }
        return libraryURL
    }

    /// The open library's folder.
    var openLibraryPath: String { Self.openLibraryURL.path(percentEncoded: false) }

    var isOwnLibraryOpen: Bool { Self.openSharedFolder == nil }

    /// What this person may do here; nil while not known (own library).
    var myRole: CollabRole? { backend?.myRole() }

    // MARK: Refreshing

    /// Members, requests and the shared libraries, from the core (no network).
    func refreshCollab() {
        sharedLibraries = CoreBridge.sharedLibraries()
        guard let backend, syncInfo.isEnabled || backend.isShared() else {
            members = []
            joinRequests = []
            isShared = false
            return
        }
        members = backend.members()
        joinRequests = backend.joinRequests()
        isShared = backend.isShared()
        showAuthors = backend.isShared() && backend.showAuthors()
    }

    /// Presence comes in bursts (a stroke is 30 messages a second); the
    /// screens read it at most once a frame.
    func schedulePeersRefresh() {
        guard !peersRefreshPending else { return }
        peersRefreshPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 60) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.peersRefreshPending = false
                let fresh = self.backend?.peers() ?? []
                if fresh != self.peers { self.peers = fresh }
                self.refreshFollow()
            }
        }
    }

    // MARK: Follow

    /// Follows another person: this screen shows their note or page.
    func follow(_ peer: CollabPeer) {
        do {
            try backend?.follow(personID: peer.personID)
        } catch {
            errorMessage = error.userMessage
        }
        refreshFollow()
    }

    func unfollow() {
        backend?.unfollow()
        refreshFollow()
    }

    /// Reads whom this device follows; opens what they have open when it
    /// is not open here. The editors move to their page and place.
    func refreshFollow() {
        let target = backend?.followTarget()
        let fresh = backend?.followers() ?? []
        if fresh != followers { followers = fresh }
        guard target != followTarget else { return }
        followTarget = target
        guard let target, let item = target.item, item != presentedPath else { return }
        open(path: item, pageID: target.page)
    }

    // MARK: Authors

    func setShowAuthors(_ show: Bool) {
        backend?.setShowAuthors(show)
        showAuthors = show
        authorsRevision += 1
    }

    // MARK: Mounts

    /// The shared items shown in `folder`.
    func mounts(in folder: String) -> [CollabMount] {
        backend?.mounts(in: folder) ?? []
    }

    /// The shared library of a mount on this iPad, if it joined it.
    func library(of mount: CollabMount) -> SharedLibraryRef? {
        sharedLibraries.first { $0.id == mount.libraryID }
    }

    /// Opens what a mount shows: its library, then the item in it.
    func openMount(_ mount: CollabMount) {
        guard let ref = library(of: mount) else {
            show(CLB.tr("“\(mount.name)” is shared with you on another device. Join it here with an invite."))
            return
        }
        openSharedLibrary(ref)
        guard !mount.item.isEmpty else { return }
        switch mount.kind {
        case .note, .notebook: open(path: mount.item)
        case .folder: folderRequest = mount.item
        case .library: break
        }
    }

    /// Shows a shared library in this person's own library.
    func mountInOwnLibrary(_ ref: SharedLibraryRef) {
        guard isOwnLibraryOpen else { return }
        do {
            try backend?.addLibraryMount(folder: "", libraryID: ref.id, name: ref.name)
            show(CLB.tr("“\(ref.name)” is now in My library"))
            changed()
        } catch {
            errorMessage = error.userMessage
        }
    }

    func removeMount(_ mount: CollabMount) {
        perform { try $0.removeMount(id: mount.id) }
    }

    /// Other people with `path` open.
    func peers(on path: String?) -> [CollabPeer] {
        guard let path else { return [] }
        return peers.filter { $0.item == path }
    }

    // MARK: Switching

    /// Opens another library in every window: a shared one by its folder,
    /// or this device's own with nil. `backend` is one the core already
    /// opened there (just joined or shared).
    func switchLibrary(toShared folder: String?, backend opened: LibraryBackend? = nil) {
        backend?.presenceLeave()
        backend?.pauseSync()
        isSwitchingLibrary = true
        NotificationCenter.default.post(name: Self.libraryWillChange, object: self)
        closeLibrary()
        Self.openSharedFolder = folder
        isSwitchingLibrary = false
        adopt(opened)
        NotificationCenter.default.post(name: Self.libraryReplaced, object: self)
        refreshCollab()
    }

    /// Opens a shared library, or this person's own (on the iPad or in a
    /// picked folder) with nil.
    func openSharedLibrary(_ ref: SharedLibraryRef?) {
        let folder = ref.map { URL(fileURLWithPath: $0.path).lastPathComponent }
        guard folder != Self.openSharedFolder else { return }
        switchLibrary(toShared: folder)
    }

    /// A new empty folder for a shared library, named like it.
    static func newSharedFolder(named name: String) throws -> URL {
        let manager = FileManager.default
        let root = CoreBridge.sharedLibrariesURL
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        let base = name.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespaces)
        var candidate = base.isEmpty ? CLB.tr("Shared library") : base
        var n = 2
        while manager.fileExists(atPath: root.appendingPathComponent(candidate).path(percentEncoded: false)) {
            candidate = "\(base) \(n)"
            n += 1
        }
        return root.appendingPathComponent(candidate, isDirectory: true)
    }

    // MARK: Sharing an item

    /// Makes a shared library of a folder or note and opens it. The item
    /// goes to this library's trash (docs/collaboration.md 2).
    func share(_ entry: LibraryEntry, as personName: String) async throws {
        guard let backend else { return }
        let target = try Self.newSharedFolder(named: entry.name)
        let path = entry.path
        let targetPath = target.path(percentEncoded: false)
        let shared = try await Task.detached(priority: .userInitiated) {
            try UncheckedSendable(backend.shareItem(path: path, targetPath: targetPath, personName: personName))
        }.value.value
        switchLibrary(toShared: target.lastPathComponent, backend: shared)
    }

    // MARK: Network calls off the main thread

    func answerJoinRequest(id: String, accept: Bool, lock: AppLockController? = nil) async throws -> Bool {
        let lock = lock ?? AppLockController.shared
        guard lock.allowsSensitiveUI, let backend else { return false }
        let answers = lock.requestAnswers
        let boxed = UncheckedSendable(backend)
        let sent = try await Task.detached(priority: .userInitiated) {
            try answers.sendIfAllowed { try boxed.value.answerJoinRequest(id: id, accept: accept) }
        }.value
        if sent { refreshCollab() }
        return sent
    }

    /// Runs a call that waits for the server, then refreshes the people.
    func collab(_ work: @escaping @Sendable (LibraryBackend) throws -> Void) async throws {
        guard let backend else { return }
        let boxed = UncheckedSendable(backend)
        try await Task.detached(priority: .userInitiated) {
            try work(boxed.value)
        }.value
        refreshCollab()
    }
}
