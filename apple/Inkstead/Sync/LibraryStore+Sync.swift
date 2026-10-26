// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Network
import SwiftUI
import UIKit

/// A document another device changed. Each one is new, so `onChange` fires
/// even when the same note changes twice.
struct RemoteDocumentChange: Equatable {
    let id = UUID()
    /// Nil when the core did not say which document.
    let path: String?

    /// Whether an editor showing `path` should pull remote edits.
    func concerns(_ path: String?) -> Bool {
        guard let changed = self.path, let path else { return true }
        return changed == path || LibraryPath.isInside(changed, folder: path) || LibraryPath.isInside(path, folder: changed)
    }
}

/// Watches the network and tells the core whether it is worth connecting.
final class NetworkMonitor: @unchecked Sendable {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "org.inkstead.network", qos: .utility)

    init(onChange: @escaping @Sendable (Bool) -> Void) {
        monitor.pathUpdateHandler = { path in
            onChange(path.status == .satisfied)
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }
}

/// The notebook a new library starts with. When this device joins another
/// library and the notebook was never touched, it is left behind instead of
/// being added to the joined library.
enum StarterContent {
    private static let pathKey = "library.starter.path"
    private static let modifiedKey = "library.starter.modified"

    static func remember(_ entry: LibraryEntry) {
        UserDefaults.standard.set(entry.path, forKey: pathKey)
        UserDefaults.standard.set(entry.modifiedMs, forKey: modifiedKey)
    }

    static func isUntouchedStarter(_ entry: LibraryEntry) -> Bool {
        let defaults = UserDefaults.standard
        guard entry.kind == .notebook, defaults.string(forKey: pathKey) == entry.path,
              let modified = defaults.object(forKey: modifiedKey) as? Int64 else { return false }
        return entry.modifiedMs <= modified
    }

    static func forget() {
        UserDefaults.standard.removeObject(forKey: pathKey)
        UserDefaults.standard.removeObject(forKey: modifiedKey)
    }
}

extension LibraryStore {
    /// Posted before a window replaces the library, so the other windows let go of it.
    static let libraryWillChange = Notification.Name("org.inkstead.libraryWillChange")
    /// Posted when a window replaced the library (or gave up), so the other windows reopen it.
    static let libraryReplaced = Notification.Name("org.inkstead.libraryReplaced")

    /// How long "Continue where you left off" offers a position (SYN-11).
    static let handoffWindow: TimeInterval = 24 * 60 * 60
    private static let handoffDismissedKey = "sync.handoffDismissedMs"

    // MARK: Start and stop

    func startSync() {
        guard let backend else { return }
        eventSubscription = backend.events.subscribe { [weak self] event in
            // FIFO, so a document change never overtakes the tree change before it.
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.handle(event) }
            }
        }
        networkMonitor = NetworkMonitor { [weak backend] online in
            backend?.setOnline(online)
        }
        if libraryObservers.isEmpty {
            let center = NotificationCenter.default
            libraryObservers.append(center.addObserver(forName: Self.libraryWillChange, object: nil, queue: .main) { [weak self] note in
                MainActor.assumeIsolated {
                    guard let self, note.object as AnyObject? !== self else { return }
                    self.isSwitchingLibrary = true
                    self.closeLibrary()
                }
            })
            // App-wide, not per window: one window in the background must
            // not pause sync for another that is still in front.
            libraryObservers.append(center.addObserver(
                forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.pauseSync() }
            })
            libraryObservers.append(center.addObserver(
                forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.resumeSync() }
            })
            libraryObservers.append(center.addObserver(forName: Self.libraryReplaced, object: nil, queue: .main) { [weak self] note in
                MainActor.assumeIsolated {
                    guard let self, note.object as AnyObject? !== self else { return }
                    self.isSwitchingLibrary = false
                    self.adopt(nil)
                }
            })
        }
        AppSettings.shared.attach(backend)
        refreshSyncStatus()
        refreshHandoff()
    }

    func stopSync() {
        eventSubscription = nil
        networkMonitor = nil
        treeRefresh?.cancel()
        indexRefresh?.cancel()
        AppSettings.shared.detach()
        syncInfo = .off
        pairingRequest = nil
        handoff = nil
    }

    // MARK: Events

    func handle(_ event: LibraryEvent) {
        switch event.kind {
        case .tree:
            scheduleTreeRefresh()
        case .document:
            remoteDocument = RemoteDocumentChange(path: event.path)
            scheduleTreeRefresh()
        case .status:
            refreshSyncStatus()
        case .settings:
            AppSettings.shared.pullSynced()
            settingsRevision += 1
        case .handoff:
            refreshHandoff()
        }
    }

    /// Lists reload at most a few times a second while changes stream in,
    /// and the search index catches up once they settle.
    private func scheduleTreeRefresh() {
        if treeRefresh == nil {
            treeRefresh = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(150))
                guard let self, !Task.isCancelled else { return }
                self.treeRefresh = nil
                self.changed()
            }
        }
        indexRefresh?.cancel()
        indexRefresh = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self, !Task.isCancelled else { return }
            self.reindex()
        }
    }

    func refreshSyncStatus() {
        guard let backend else {
            syncInfo = .off
            pairingRequest = nil
            return
        }
        let info = backend.syncStatus()
        if info != syncInfo { syncInfo = info }
        let request = backend.pairingRequest()
        if request != pairingRequest { pairingRequest = request }
    }

    /// Adds the device waiting in Add a device, or turns it away. Only an
    /// added device gets the keys.
    func answerPairing(accept: Bool) async throws {
        guard let backend else { return }
        defer { refreshSyncStatus() }
        try await Task.detached(priority: .userInitiated) { try backend.answerPairing(accept: accept) }.value
    }

    // MARK: Lifecycle

    /// The app went to the background: save, then let the core rest.
    func pauseSync() {
        backend?.pauseSync()
    }

    /// The app is back: the core reconnects and rescans the folder.
    func resumeSync() {
        guard let backend else { return }
        backend.resumeSync()
        refreshSyncStatus()
        refreshHandoff()
    }

    // MARK: Continue where you left off

    func refreshHandoff() {
        guard let backend, let next = backend.handoff() else {
            handoff = nil
            return
        }
        let dismissed = UserDefaults.standard.object(forKey: Self.handoffDismissedKey) as? Int64 ?? 0
        let fresh = Date().timeIntervalSince(next.at) < Self.handoffWindow
        let alreadyOpen = presented != nil && presentedPath == next.path
        handoff = fresh && next.atMs > dismissed && !alreadyOpen ? next : nil
    }

    func dismissHandoff() {
        guard let handoff else { return }
        UserDefaults.standard.set(handoff.atMs, forKey: Self.handoffDismissedKey)
        withAnimation(Tokens.Motion.easeOut.animation(duration: Tokens.Motion.medium)) {
            self.handoff = nil
        }
    }

    /// Opens the item and page from the banner.
    func continueHandoff() {
        guard let handoff else { return }
        let page = handoff.pageID
        open(path: handoff.path, from: nil)
        requestedPageID = page
    }

    /// The notebook editor turned to another page.
    func notePosition(pageID: String?) {
        guard let backend, let path = presentedPath else { return }
        backend.setPosition(path: path, pageID: pageID)
    }

    /// A note opened by following a link inside the editor.
    func notePosition(path: String) {
        backend?.setPosition(path: path, pageID: nil)
    }

    // MARK: Turning sync on and off

    /// Turns sync on for this library (first device). Returns the recovery
    /// code to show once, or nil when it failed (the error is in `errorMessage`).
    func enableSync(serverURL: String, deviceName: String) async -> String? {
        guard let backend else { return nil }
        SyncIdentity.deviceName = deviceName
        let platform = SyncIdentity.platform
        do {
            let code = try await Task.detached(priority: .userInitiated) {
                _ = try backend.enableSync(serverURL: serverURL, deviceName: deviceName, platform: platform)
                return try backend.recoveryCode()
            }.value
            refreshSyncStatus()
            AppSettings.shared.attach(backend)
            return code
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func disableSync() {
        guard let backend else { return }
        do {
            try backend.disableSync()
        } catch {
            errorMessage = error.localizedDescription
        }
        refreshSyncStatus()
    }
}
