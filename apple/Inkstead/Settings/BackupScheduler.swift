// SPDX-License-Identifier: GPL-3.0-or-later

import BackgroundTasks
import Foundation
import Observation

/// Runs backups to the WebDAV server or the backup folder (SYN-19): by hand
/// from Settings, when the app comes to the front and one is due, and in a
/// background processing task while the iPad charges on a network.
@MainActor
@Observable
final class BackupScheduler {
    static let shared = BackupScheduler()
    static let processingTask = "org.inkstead.app.backup"

    /// True while a backup runs.
    private(set) var isRunning = false
    /// Bumped after every attempt; the settings page reloads on it.
    private(set) var revision = 0

    /// The open library.
    @ObservationIgnored weak var store: LibraryStore?

    /// Called from the app's init.
    func install() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.processingTask, using: nil) { task in
            guard let processing = task as? BGProcessingTask else { task.setTaskCompleted(success: false); return }
            Task { @MainActor in
                BackupScheduler.shared.handle(processing)
            }
        }
    }

    /// Asks for a background run in a few hours, while charging on a network.
    func scheduleProcessing() {
        guard let backend = store?.backend, backend.backupConfig().isSetUp,
              backend.backupConfig().frequency != .off else { return }
        let request = BGProcessingTaskRequest(identifier: Self.processingTask)
        request.requiresNetworkConnectivity = true
        request.requiresExternalPower = true
        request.earliestBeginDate = Date().addingTimeInterval(6 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// The app came to the front: back up when the schedule says so.
    func runIfDue() {
        guard let backend = store?.backend, !isRunning, backend.isBackupDue() else { return }
        Task { _ = await backUp() }
    }

    /// Makes a backup now. Returns the error text, or nil after a success.
    @discardableResult
    func backUp() async -> String? {
        guard let backend = store?.backend, !isRunning else { return nil }
        let config = backend.backupConfig()
        guard let password = BackupPassword.password(for: config) else {
            return L10n.tr("Enter the app password again.")
        }
        isRunning = true
        let box = UncheckedSendable(backend)
        let result: String? = await Task.detached(priority: .utility) {
            do {
                _ = try BackupFolder.withAccess(config) { try box.value.backUpNow(password: password) }
                return nil
            } catch {
                return error.userMessage
            }
        }.value
        isRunning = false
        revision += 1
        scheduleProcessing()
        return result
    }

    private func handle(_ task: BGProcessingTask) {
        let work = Task { @MainActor in
            if let backend = store?.backend, backend.isBackupDue() {
                _ = await backUp()
            } else {
                scheduleProcessing()
            }
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = { work.cancel() }
    }
}
