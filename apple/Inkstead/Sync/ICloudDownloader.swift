// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Keeps every file in the iCloud container's `Sync` folder on the iPad
/// (M8). The core reads that folder like a mailbox and skips files iCloud
/// has not downloaded yet (`.name.icloud`); this asks iCloud for them as
/// soon as they appear. Runs on the main thread, as NSMetadataQuery wants.
@MainActor
final class ICloudDownloader {
    let folder: URL
    private let query: NSMetadataQuery
    private var observers: [NSObjectProtocol] = []
    private let onArrival: () -> Void

    init(folder: URL, query: NSMetadataQuery = NSMetadataQuery(), onArrival: @escaping () -> Void) {
        self.folder = folder
        self.query = query
        self.onArrival = onArrival
    }

    func start() -> Bool {
        query.searchScopes = [NSMetadataQueryUbiquitousDataScope]
        let directory = folder.standardizedFileURL.path(percentEncoded: false)
        let prefix = directory.hasSuffix("/") ? directory : directory + "/"
        query.predicate = NSPredicate(format: "%K BEGINSWITH %@", NSMetadataItemPathKey, prefix)
        let center = NotificationCenter.default
        for name in [Notification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate] {
            observers.append(center.addObserver(forName: name, object: query, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.download() }
            })
        }
        guard query.start() else {
            stop()
            return false
        }
        return true
    }

    func stop() {
        query.stop()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    private func download() {
        query.disableUpdates()
        defer { query.enableUpdates() }
        var arrived = false
        for case let item as NSMetadataItem in query.results {
            guard let url = item.value(forAttribute: NSMetadataItemURLKey) as? URL else { continue }
            let status = item.value(forAttribute: NSMetadataUbiquitousItemDownloadingStatusKey) as? String
            if status == NSMetadataUbiquitousItemDownloadingStatusCurrent {
                arrived = true
            } else {
                try? FileManager.default.startDownloadingUbiquitousItem(at: url)
            }
        }
        if arrived { onArrival() }
    }
}
