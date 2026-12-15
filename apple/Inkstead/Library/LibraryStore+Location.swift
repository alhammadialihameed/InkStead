// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Where the library is (M8): on this iPad, or in a folder the person picked
// in iCloud Drive, Google Drive, OneDrive or another provider. And iCloud
// sync, which keeps its files in the app's iCloud container.

extension LibraryStore {
    // MARK: Watching a picked folder

    func startCloudFolder() {
        if let backend, let folder = backend.cloudFolder, folder.isCloudFolder, Self.isInFolder {
            cloudFolderInfo = .empty
            let watcher = CloudFolderWatcher(root: Self.libraryURL, backend: folder) { [weak self] info in
                guard let self else { return }
                self.cloudFolderInfo = info
                self.scheduleTreeRefresh()
            }
            folderWatcher = watcher
            watcher.start()
        } else {
            cloudFolderInfo = nil
        }
        scheduleICloudRestart()
    }

    func stopCloudFolder() {
        folderWatcher?.stop()
        folderWatcher = nil
        stopICloudDownloads()
    }

    func stopICloudDownloads() {
        iCloudRestart?.cancel()
        iCloudRestart = nil
        iCloudGeneration += 1
        iCloudDownloader?.stop()
        iCloudDownloader = nil
    }

    /// "Check now": rescans at once.
    func checkFolderNow() {
        folderWatcher?.scheduleRescan(after: 0)
    }

    // MARK: Switching

    /// Opens the library in `folder` (nil: the one on this iPad). Nothing is
    /// copied or deleted; the other library stays as it is.
    func switchLibrary(to folder: LibraryFolder?) {
        let previous = LibraryPlace.folder
        backend?.pauseSync()
        NotificationCenter.default.post(name: Self.libraryWillChange, object: self)
        closeLibrary()
        LibraryPlace.folder = folder
        // This person's own library, not a shared one (M8).
        Self.openSharedFolder = nil
        if let folder, let url = LibraryPlace.resolve(folder) {
            // A library made in the picked folder ("New library in a folder…").
            if folder.subpath != nil {
                var failure: NSError?
                NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &failure) { target in
                    try? FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
                }
            }
            // Brings down what is missing before the core reads the folder.
            NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: nil) { _ in }
        }
        adopt(nil)
        if !isLoaded {
            // The folder could not be opened: back to where it was.
            LibraryPlace.folder = previous
            adopt(nil)
        }
        NotificationCenter.default.post(name: Self.libraryReplaced, object: self)
    }

    // MARK: iCloud sync

    func scheduleICloudRestart() {
        guard ICloudContainer.isConfigured, !SafeMode.active, iCloudDownloader == nil, iCloudRestart == nil else { return }
        let generation = iCloudGeneration
        iCloudRestart = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            await startICloudSync()
            if generation == iCloudGeneration { iCloudRestart = nil }
        }
    }

    /// iCloud sync was turned on on this iPad: tells the core where the
    /// container is now (it can move) and keeps its files downloaded.
    func startICloudSync(resolve: @escaping @Sendable () -> URL? = { ICloudContainer.syncFolder() },
                         query: NSMetadataQuery = NSMetadataQuery()) async {
        guard let backend = await iCloudBackendForRestart() else { return }
        await connectICloud(backend, resolve: resolve, query: query)
    }

    func iCloudBackendForRestart() async -> LibraryBackend? {
        guard let backend, !SafeMode.active else { return nil }
        let generation = iCloudGeneration
        await updateSyncStatus()
        guard !Task.isCancelled, self.backend === backend, generation == iCloudGeneration,
              syncInfo.isEnabled, !syncInfo.secretsMissing, !syncInfo.secretsUnavailable,
              syncInfo.clouds.contains(.iCloud) else { return nil }
        return backend
    }

    /// Syncs through the iCloud container, turning sync on first when it was
    /// off. Returns the recovery code on a first device.
    func connectICloud() async -> SyncSetupResult {
        guard let backend else { return .failed }
        let wasOff = !syncInfo.isEnabled
        let generation = iCloudGeneration
        guard await connectICloud(backend) else { return .failed }
        let code = wasOff ? (try? backend.recoveryCode()) : nil
        await updateSyncStatus()
        guard self.backend === backend, generation == iCloudGeneration else { return .cancelled }
        AppSettings.shared.attach(backend)
        return .done(recoveryCode: code)
    }

    @discardableResult
    private func connectICloud(_ backend: LibraryBackend,
                               resolve: @escaping @Sendable () -> URL? = { ICloudContainer.syncFolder() },
                               query: NSMetadataQuery = NSMetadataQuery()) async -> Bool {
        let generation = iCloudGeneration
        let box = UncheckedSendable(backend)
        do {
            let resolved = await Task.detached(priority: .userInitiated) { resolve() }.value
            guard self.backend === backend, generation == iCloudGeneration, !Task.isCancelled else { return false }
            guard let folder = resolved else { throw ICloudError.unavailable }
            let result = await Self.onCoreQueue {
                Result { _ = try box.value.enableFolderSync(.iCloud, folder: folder.path(percentEncoded: false)) }
            }
            guard self.backend === backend, generation == iCloudGeneration else { return false }
            _ = try result.get()
            if iCloudDownloader?.folder != folder {
                iCloudDownloader?.stop()
                iCloudDownloader = nil
                let downloader = ICloudDownloader(folder: folder, query: query) { [weak self] in self?.syncNow() }
                // Keep the successful core setup and its recovery code even
                // if metadata is not ready. Foregrounding retries the query.
                if downloader.start() { iCloudDownloader = downloader }
            }
            return true
        } catch {
            errorMessage = error.userMessage
            return false
        }
    }
}

enum ICloudError: LocalizedError {
    case unavailable

    var errorDescription: String? {
        L10n.tr("iCloud isn't available. Check that you're signed in to iCloud in Settings.")
    }
}
