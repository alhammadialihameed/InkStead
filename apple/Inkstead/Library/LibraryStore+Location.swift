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
                self.cloudFolderScans += 1
                self.scheduleTreeRefresh()
            }
            folderWatcher = watcher
            watcher.start()
            announceCloudDevice(folder)
        } else {
            cloudFolderInfo = nil
        }
        Task { await startICloudSync() }
    }

    func stopCloudFolder() {
        folderWatcher?.stop()
        folderWatcher = nil
        iCloudDownloader?.stop()
        iCloudDownloader = nil
    }

    /// Writes this device's name and platform into the folder, so the other
    /// devices list it by name (#176). The core leaves an unchanged file be.
    func announceCloudDevice(_ folder: CloudFolderBackend) {
        let name = SyncIdentity.deviceName
        let platform = SyncIdentity.platform
        let box = UncheckedSendable(folder)
        Task.detached(priority: .utility) {
            try? box.value.setDeviceInfo(name: name, platform: platform)
        }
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

    /// iCloud sync was turned on on this iPad: tells the core where the
    /// container is now (it can move) and keeps its files downloaded.
    func startICloudSync() async {
        guard let backend, ICloudContainer.isConfigured else { return }
        await updateSyncStatus()
        guard syncInfo.clouds.contains(.iCloud) else { return }
        await connectICloud(backend)
    }

    /// Syncs through the iCloud container, turning sync on first when it was
    /// off. Returns the recovery code on a first device.
    func connectICloud() async -> SyncSetupResult {
        guard let backend else { return .failed }
        let wasOff = !syncInfo.isEnabled
        guard await connectICloud(backend) else { return .failed }
        let code = wasOff ? (try? backend.recoveryCode()) : nil
        await updateSyncStatus()
        AppSettings.shared.attach(backend)
        return .done(recoveryCode: code)
    }

    @discardableResult
    private func connectICloud(_ backend: LibraryBackend) async -> Bool {
        let box = UncheckedSendable(backend)
        do {
            let folder = try await Task.detached(priority: .userInitiated) { () -> URL in
                guard let folder = ICloudContainer.syncFolder() else { throw ICloudError.unavailable }
                _ = try box.value.enableFolderSync(.iCloud, folder: folder.path(percentEncoded: false))
                return folder
            }.value
            if iCloudDownloader == nil {
                let downloader = ICloudDownloader(folder: folder) { [weak self] in self?.syncNow() }
                iCloudDownloader = downloader
                downloader.start()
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
