// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Keeps a library in a cloud folder up to date (M8, docs/cloud-folders.md).
///
/// As a file presenter it hears when the provider changes something in the
/// folder; then, when the app comes to the foreground and every 30 seconds,
/// it rescans: a coordinated read of the folder (which makes the provider
/// bring what is missing and lets other writers finish), and inside it the
/// core's `rescan()`. Files the core reports as not on the iPad yet are
/// asked for. Two versions of a file the core does not rebuild from its log
/// become two files.
final class CloudFolderWatcher: NSObject, NSFilePresenter, @unchecked Sendable {
    let presentedItemURL: URL?
    let presentedItemOperationQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .utility
        return queue
    }()

    private let root: URL
    private weak var backend: CloudFolderBackend?
    private let onStatus: @MainActor (CloudFolderInfo) -> Void
    private let lock = NSLock()
    private var pending: DispatchWorkItem?
    private var timer: DispatchSourceTimer?
    private var running = false
    private let work = DispatchQueue(label: "org.inkstead.cloud-folder", qos: .utility)

    init(root: URL, backend: CloudFolderBackend, onStatus: @escaping @MainActor (CloudFolderInfo) -> Void) {
        self.root = root
        presentedItemURL = root
        self.backend = backend
        self.onStatus = onStatus
        super.init()
    }

    func start() {
        NSFileCoordinator.addFilePresenter(self)
        let timer = DispatchSource.makeTimerSource(queue: work)
        timer.schedule(deadline: .now() + 30, repeating: 30)
        timer.setEventHandler { [weak self] in self?.rescanNow() }
        timer.resume()
        lock.withLock { self.timer = timer }
        scheduleRescan(after: 0)
    }

    func stop() {
        NSFileCoordinator.removeFilePresenter(self)
        lock.withLock {
            timer?.cancel()
            timer = nil
            pending?.cancel()
            pending = nil
        }
    }

    /// Rescans after `seconds`; a later call replaces an earlier one, so a
    /// burst of changes leads to one scan.
    func scheduleRescan(after seconds: Double) {
        let item = DispatchWorkItem { [weak self] in self?.rescanNow() }
        lock.withLock {
            pending?.cancel()
            pending = item
        }
        work.asyncAfter(deadline: .now() + seconds, execute: item)
    }

    private func rescanNow() {
        guard let backend else { return }
        let busy = lock.withLock {
            defer { running = true }
            return running
        }
        guard !busy else { return }
        defer { lock.withLock { running = false } }

        var info: CloudFolderInfo?
        var coordinationError: NSError?
        NSFileCoordinator(filePresenter: self).coordinate(readingItemAt: root, options: [], error: &coordinationError) { url in
            info = try? backend.rescan()
            _ = url
        }
        guard let info else { return }
        requestDownloads(info.notLocal)
        let report = onStatus
        Task { @MainActor in report(info) }
    }

    /// Asks the provider for files that are not on the iPad yet.
    private func requestDownloads(_ paths: [String]) {
        let manager = FileManager.default
        for path in paths.prefix(200) {
            let url = root.appendingPathComponent(path)
            if manager.isUbiquitousItem(at: url) {
                try? manager.startDownloadingUbiquitousItem(at: url)
            } else {
                // A File Provider brings an item for a coordinated read.
                NSFileCoordinator(filePresenter: self).coordinate(
                    readingItemAt: url, options: [.withoutChanges], error: nil
                ) { _ in }
            }
        }
    }

    // MARK: NSFilePresenter

    func presentedItemDidChange() {
        scheduleRescan(after: 2)
    }

    func presentedSubitemDidChange(at url: URL) {
        keepConflictVersions(of: url)
        scheduleRescan(after: 2)
    }

    func presentedSubitem(at oldURL: URL, didMoveTo newURL: URL) {
        scheduleRescan(after: 2)
    }

    func accommodatePresentedSubitemDeletion(at url: URL, completionHandler: @escaping (Error?) -> Void) {
        scheduleRescan(after: 2)
        completionHandler(nil)
    }

    /// Two versions of one file (edited on two devices before they synced):
    /// the other versions become files of their own next to it, unless the
    /// core rebuilds the file from its log anyway.
    private func keepConflictVersions(of url: URL) {
        guard let versions = NSFileVersion.unresolvedConflictVersionsOfItem(at: url), !versions.isEmpty else { return }
        let rootPath = root.standardizedFileURL.path(percentEncoded: false)
        let filePath = url.standardizedFileURL.path(percentEncoded: false)
        guard filePath.hasPrefix(rootPath) else { return }
        let rel = String(filePath.dropFirst(rootPath.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let keep = !CoreBridge.rebuiltFromLog(path: rel)
        let coordinator = NSFileCoordinator(filePresenter: self)
        for version in versions {
            if keep {
                let name = CoreBridge.conflictCopyName(
                    path: rel, deviceName: version.localizedNameOfSavingComputer ?? "",
                    at: version.modificationDate ?? Date()
                )
                let target = root.appendingPathComponent(name)
                coordinator.coordinate(writingItemAt: target, options: [.forReplacing], error: nil) { dest in
                    try? FileManager.default.copyItem(at: version.url, to: dest)
                }
            }
            version.isResolved = true
        }
        try? NSFileVersion.removeOtherVersionsOfItem(at: url)
    }
}
