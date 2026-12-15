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
///
/// A network that comes back is passed on at once. One that goes away is
/// passed on only when it stays away for `offlineDelay`: right after launch
/// (and on the simulator) the first path is often "unsatisfied" for a moment,
/// and that parked the core as Offline until the next path update (item C4).
final class NetworkMonitor: @unchecked Sendable {
    static let offlineDelay: TimeInterval = 2

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "org.inkstead.network", qos: .utility)
    /// Counts path updates, so a late "offline" never overrides a newer "online".
    private var generation = 0
    /// What the core was told last; nil before the first path.
    private var reported: Bool?

    init(onChange: @escaping @Sendable (Bool) -> Void) {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            self.generation += 1
            let online = path.status == .satisfied
            if online {
                if self.reported != true { self.reported = true; onChange(true) }
                return
            }
            let generation = self.generation
            self.queue.asyncAfter(deadline: .now() + Self.offlineDelay) { [weak self] in
                guard let self, self.generation == generation, self.reported != false else { return }
                self.reported = false
                onChange(false)
            }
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

    /// Where the sample notebook was put in this library, if it was.
    static var path: String? { UserDefaults.standard.string(forKey: pathKey) }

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
            // M9: safe mode keeps sync paused for this run (PLT-14).
            guard !SafeMode.active else { return }
            backend?.setOnline(online)
        }
        if SafeMode.active { pauseSync() }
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
        beginFirstConnect()
        refreshSyncStatus()
        refreshHandoff()
        refreshCollab()
    }

    /// How long a connection attempt after launch or coming back may take
    /// before "Offline" shows; the core waits up to 15 s for the server.
    static let firstConnectGrace: TimeInterval = 15

    /// From now until the core is online (or the grace runs out), an
    /// "Offline" from the core shows as Connecting: the first attempt is
    /// still running, nothing is wrong yet (item C4).
    func beginFirstConnect() {
        syncStartedAt = .now
        firstConnectUntil = Date().addingTimeInterval(Self.firstConnectGrace)
        firstConnectEnd?.cancel()
        firstConnectEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.firstConnectGrace + 0.1))
            guard !Task.isCancelled else { return }
            self?.refreshSyncStatus()
        }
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
        members = []
        joinRequests = []
        peers = []
        isShared = false
    }

    // MARK: Events

    func handle(_ event: LibraryEvent) {
        switch event.kind {
        case .tree:
            scheduleTreeRefresh()
        case .document:
            remoteDocument = RemoteDocumentChange(path: event.path)
            if showAuthors { authorsRevision += 1 }
            scheduleTreeRefresh()
        case .status:
            refreshSyncStatus()
        case .settings:
            if event.path == "encryption" {
                refreshEncryption()
                return
            }
            if event.path == "study" {
                studyRevision += 1
            } else {
                AppSettings.shared.pullSynced()
                settingsRevision += 1
            }
        case .handoff:
            refreshHandoff()
        case .presence:
            schedulePeersRefresh()
        case .members:
            refreshCollab()
        }
    }

    /// Lists reload at most a few times a second while changes stream in,
    /// and the search index catches up once they settle.
    func scheduleTreeRefresh() {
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

    /// The core's calls for the status, devices and positions can wait on
    /// its database while sync applies a large batch, for many seconds with
    /// a LAN peer sending its changes. None of them runs on the main thread:
    /// they run here, in order, and the answers are published on the main
    /// actor.
    static let coreQueue = DispatchQueue(label: "org.inkstead.sync.core", qos: .userInitiated)

    /// Runs `body` on `coreQueue` and returns its result.
    nonisolated static func onCoreQueue<T: Sendable>(_ body: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            coreQueue.async { continuation.resume(returning: body()) }
        }
    }

    /// Reads the status in the background and publishes it. Events that
    /// arrive while a read is running cause one more read afterwards, not
    /// one per event. Returns at once.
    func refreshSyncStatus() {
        guard backend != nil else {
            syncInfo = .off
            pairingRequest = nil
            return
        }
        if isReadingSyncStatus {
            syncStatusIsStale = true
            return
        }
        Task { await updateSyncStatus() }
    }

    /// Reads the status in the background and returns once it is published.
    func updateSyncStatus() async {
        guard let backend else {
            syncInfo = .off
            pairingRequest = nil
            let waiting = syncStatusWaiters
            syncStatusWaiters.removeAll()
            for waiter in waiting { waiter.resume() }
            return
        }
        if isReadingSyncStatus {
            // Callers such as iCloud startup need the next published status.
            // A notification alone can return immediately in refreshSyncStatus.
            syncStatusIsStale = true
            await withCheckedContinuation { syncStatusWaiters.append($0) }
            return
        }
        isReadingSyncStatus = true
        // Resume only the callers queued before this read. Incoming events
        // may trigger another pass without delaying these callers again.
        let waiting = syncStatusWaiters
        syncStatusWaiters.removeAll()
        let box = UncheckedSendable(backend)
        let (info, request) = await Self.onCoreQueue {
            let backend = box.value
            let info = Perf.measure("syncStatus") { backend.syncStatus() }
            let request = Perf.measure("pairingRequest") { backend.pairingRequest() }
            return UncheckedSendable((info, request))
        }.value
        isReadingSyncStatus = false
        // The library may have been closed or replaced meanwhile.
        if self.backend === backend {
            let info = presentedStatus(info)
            let turnedOn = info.isEnabled && !syncInfo.isEnabled
            if info != syncInfo { syncInfo = info }
            // The position read before the status was known was dropped.
            if turnedOn { refreshHandoff() }
            // UI tests: a demo device asks while sync is on (DemoJoinRequest).
            let request = info.isEnabled ? (DemoJoinRequest.request ?? request) : request
            if request != pairingRequest { pairingRequest = request }
            if !info.isEnabled, handoff != nil { handoff = nil }
        }
        for waiter in waiting { waiter.resume() }
        if syncStatusIsStale {
            syncStatusIsStale = false
            await updateSyncStatus()
        }
    }

    /// The core's status as the app shows it: during the first connection
    /// Offline reads Connecting. Logs how long it took to get online.
    private func presentedStatus(_ info: SyncInfo) -> SyncInfo {
        if info.phase != lastLoggedPhase {
            lastLoggedPhase = info.phase
            let since = syncStartedAt.map { ContinuousClock.now - $0 } ?? .zero
            Perf.log.notice("sync \(info.phase.rawValue, privacy: .public) \(Perf.milliseconds(since), privacy: .public) ms after start, \(Perf.milliseconds(Perf.sinceProcessStart()), privacy: .public) ms after launch")
        }
        if info.phase == .online || info.phase == .off {
            firstConnectUntil = nil
            firstConnectEnd?.cancel()
        }
        let connecting = firstConnectUntil.map { Date() < $0 } ?? false
        return info.duringFirstConnect(connecting)
    }

    /// Adds the device waiting in Add a device, or turns it away. Only an
    /// added device gets the keys.
    func answerPairing(_ request: PairingRequestInfo, accept: Bool, lock: AppLockController? = nil) async throws -> Bool {
        let lock = lock ?? AppLockController.shared
        guard lock.allowsSensitiveUI, pairingRequest == request else { return false }
        // The demo's device is answered here (UI tests); a real one by the core.
        if DemoJoinRequest.request == request, DemoJoinRequest.answer() {
            await updateSyncStatus()
            return true
        }
        guard let backend, backend.pairingRequest() == request else { return false }
        do {
            // The core hands the answer to the waiting session without waiting for the network.
            try backend.answerPairing(id: request.id, accept: accept)
        } catch {
            await updateSyncStatus()
            throw error
        }
        await updateSyncStatus()
        return true
    }

    // MARK: Lifecycle

    /// The app went to the background: save, then let the core rest.
    func pauseSync() {
        guard let backend else { return }
        // Writing pending files can take a while; finish it in the background.
        let task = UIApplication.shared.beginBackgroundTask(withName: "org.inkstead.pause")
        let box = UncheckedSendable(backend)
        Self.coreQueue.async {
            Perf.measure("pauseSync") { box.value.pauseSync() }
            DispatchQueue.main.async { UIApplication.shared.endBackgroundTask(task) }
        }
    }

    /// The app is back: the core reconnects and rescans the folder.
    func resumeSync() {
        guard let backend, !SafeMode.active else { return }
        let box = UncheckedSendable(backend)
        Self.coreQueue.async {
            Perf.measure("resumeSync") { box.value.resumeSync() }
        }
        folderWatcher?.scheduleRescan(after: 0)
        // The container or protected storage may have been unavailable at launch.
        scheduleICloudRestart()
        beginFirstConnect()
        refreshSyncStatus()
        refreshHandoff()
    }

    /// Reconnects at once, without waiting on the core on the main thread.
    func syncNow() {
        guard let backend else { return }
        let box = UncheckedSendable(backend)
        Self.coreQueue.async { Perf.measure("syncNow") { box.value.syncNow() } }
    }

    // MARK: Continue where you left off

    /// Reads another device's position in the background. With sync off
    /// there is no banner: positions from before are not offered.
    func refreshHandoff() {
        handoffGeneration += 1
        let generation = handoffGeneration
        guard let backend else {
            handoff = nil
            return
        }
        let box = UncheckedSendable(backend)
        Task {
            let next = await Self.onCoreQueue {
                UncheckedSendable(Perf.measure("handoff") { box.value.handoff() })
            }.value
            guard generation == handoffGeneration, self.backend === backend else { return }
            applyHandoff(next)
        }
    }

    /// Shows `next` in the banner when it is fresh, not dismissed and not
    /// already open here; with sync off nothing shows.
    func applyHandoff(_ next: HandoffInfo?, now: Date = Date()) {
        guard let next, syncInfo.isEnabled else {
            handoff = nil
            return
        }
        let dismissed = UserDefaults.standard.object(forKey: Self.handoffDismissedKey) as? Int64 ?? 0
        let fresh = now.timeIntervalSince(next.at) < Self.handoffWindow
        let alreadyOpen = presented != nil && presentedPath == next.path
        handoff = fresh && next.atMs > dismissed && !alreadyOpen ? next : nil
    }

    func dismissHandoff() {
        guard let handoff else { return }
        UserDefaults.standard.set(handoff.atMs, forKey: Self.handoffDismissedKey)
        withInkExit(Tokens.Motion.bar) {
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
        let box = UncheckedSendable(backend)
        Self.coreQueue.async {
            Perf.measure("setPosition") { box.value.setPosition(path: path, pageID: pageID) }
        }
    }

    /// A note opened by following a link inside the editor.
    func notePosition(path: String) {
        guard let backend else { return }
        let box = UncheckedSendable(backend)
        Self.coreQueue.async { box.value.setPosition(path: path, pageID: nil) }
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
            await updateSyncStatus()
            AppSettings.shared.attach(backend)
            return code
        } catch {
            errorMessage = error.userMessage
            return nil
        }
    }

    /// Turns sync off on this device. Positions other devices left are
    /// forgotten with it: "Continue where you left off" goes away.
    func disableSync() {
        guard let backend else { return }
        stopICloudDownloads()
        handoff = nil
        handoffGeneration += 1
        let box = UncheckedSendable(backend)
        Task {
            let failure = await Self.onCoreQueue { () -> UncheckedSendable<Error>? in
                do {
                    try box.value.disableSync()
                    return nil
                } catch {
                    return UncheckedSendable(error)
                }
            }
            guard self.backend === backend else { return }
            if let failure {
                errorMessage = failure.value.userMessage
                scheduleICloudRestart()
            }
            await updateSyncStatus()
            if self.backend === backend { handoff = nil }
        }
    }

    // MARK: Flow 7 — Move server, device details & notices

    enum SyncActionError: LocalizedError {
        case locked
        case noLibrary

        var errorDescription: String? {
            switch self {
            case .locked: L10n.tr("Unlock Inkstead first.")
            case .noLibrary: L10n.tr("No library is open.")
            }
        }
    }

    /// Moves a synced library to another inkstead-sync server (SYN-27) off the main thread.
    func moveSyncServer(
        serverURL: String,
        inviteToken: String?,
        deleteFromOldServer: Bool,
        lock: AppLockController? = nil
    ) async throws -> MoveSyncServerResult {
        let lock = lock ?? AppLockController.shared
        guard lock.allowsSensitiveUI else { throw SyncActionError.locked }
        guard let backend else { throw SyncActionError.noLibrary }
        let normalizedInvite = inviteToken?.trimmingCharacters(in: .whitespacesAndNewlines)
        let invite = (normalizedInvite?.isEmpty ?? true) ? nil : normalizedInvite
        let box = UncheckedSendable(backend)
        let result = try await Task.detached(priority: .userInitiated) {
            try box.value.moveSyncServer(
                serverURL: serverURL,
                inviteToken: invite,
                deleteFromOldServer: deleteFromOldServer
            )
        }.value
        await updateSyncStatus()
        return result
    }

    /// Retries deleting this library's copy from a previous sync server (SYN-27).
    func deleteOldSyncServer(oldServerURL: String, lock: AppLockController? = nil) async throws {
        let lock = lock ?? AppLockController.shared
        guard lock.allowsSensitiveUI else { throw SyncActionError.locked }
        guard let backend else { throw SyncActionError.noLibrary }
        let box = UncheckedSendable(backend)
        try await Task.detached(priority: .userInitiated) {
            try box.value.deleteOldSyncServer(oldServerURL: oldServerURL)
        }.value
        await updateSyncStatus()
    }

    /// Reads detailed device info (including fingerprint) off the main thread (SYN-07).
    func deviceDetails(id: String) async -> SyncDeviceDetails? {
        guard let backend else { return nil }
        let box = UncheckedSendable(backend)
        return await Self.onCoreQueue {
            box.value.deviceDetails(id: id)
        }
    }

    /// Reads recent sync notices for Diagnostics › Recent notices off the main thread.
    func syncNotices() async -> [SyncNoticeInfo] {
        guard let backend else { return [] }
        let box = UncheckedSendable(backend)
        return await Self.onCoreQueue {
            box.value.syncNotices()
        }
    }

    /// Clears recent sync notices and refreshes status.
    func clearSyncNotices() async throws {
        guard let backend else { throw SyncActionError.noLibrary }
        let box = UncheckedSendable(backend)
        let failure = await Self.onCoreQueue { () -> UncheckedSendable<Error>? in
            do {
                try box.value.clearSyncNotices()
                return nil
            } catch {
                return UncheckedSendable(error)
            }
        }
        if let failure { throw failure.value }
        await updateSyncStatus()
    }
}

