// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// How turning on a way to sync ended.
enum SyncSetupResult: Equatable {
    /// Sync runs. The recovery code to show once, when this made the keys.
    case done(recoveryCode: String?)
    /// The person closed the sign-in page; nothing changed.
    case cancelled
    /// It did not work; the reason is in `errorMessage`.
    case failed
}

extension LibraryStore {
    // MARK: Same Wi-Fi (SYN-09)

    /// "Same Wi-Fi only": the first device turns on sync without a server.
    func enableLanOnlySync(deviceName: String) async -> SyncSetupResult {
        guard let backend else { return .failed }
        SyncIdentity.deviceName = deviceName
        let platform = SyncIdentity.platform
        do {
            // No recovery code to show: restoring with it needs a server.
            _ = try await Task.detached(priority: .userInitiated) {
                try backend.enableLanOnlySync(deviceName: deviceName, platform: platform)
            }.value
            await updateSyncStatus()
            AppSettings.shared.attach(backend)
            return .done(recoveryCode: nil)
        } catch {
            errorMessage = error.userMessage
            return .failed
        }
    }

    /// Starting or stopping the LAN listener happens in the core; off the main thread.
    func setLanEnabled(_ enabled: Bool) {
        guard let backend else { return }
        LanPreference.isEnabled = enabled
        let box = UncheckedSendable(backend)
        Task {
            await Self.onCoreQueue { Perf.measure("setLanEnabled") { box.value.setLanEnabled(enabled) } }
            refreshSyncStatus()
        }
    }

    // MARK: Own cloud (SYN-29)

    /// Signs in to the provider and syncs through it from then on. On a
    /// library without sync this is the first device: the core makes the keys.
    func connectCloud(_ service: CloudService, signIn: CloudSignIn) async -> SyncSetupResult {
        guard let backend else { return .failed }
        if service.isFolder { return await connectICloud() }
        guard service.isConfigured else {
            errorMessage = CloudSignInError.notConfigured.localizedDescription
            return .failed
        }
        let redirectURI = service.redirectURI
        do {
            let request = try backend.cloudAuthStart(service, clientID: service.clientID, redirectURI: redirectURI)
            // The stub's request already is its own redirect; there is no page to show.
            let callback: URL
            if backend.isStub {
                callback = request.url
            } else {
                callback = try await signIn.run(url: request.url, redirectURI: redirectURI)
            }
            guard CloudSignIn.isRedirect(callback, for: redirectURI) else { throw CloudSignInError.badURL }
            let redirect = callback.absoluteString
            try await Task.detached(priority: .userInitiated) {
                _ = try backend.cloudAuthFinish(redirectURL: redirect)
            }.value
            await updateSyncStatus()
            AppSettings.shared.attach(backend)
            // No recovery code: it recovers from a server, and a cloud keeps no copy to
        // recover from (SYN-08). It is offered once a server is added.
            return .done(recoveryCode: nil)
        } catch CloudSignInError.cancelled {
            return .cancelled
        } catch {
            errorMessage = error.userMessage
            return .failed
        }
    }

    /// Stops syncing through the provider on this device. The folder in the
    /// cloud stays, so other devices keep working.
    func disconnectCloud(_ service: CloudService) {
        guard let backend else { return }
        if service.isFolder { stopICloudDownloads() }
        let box = UncheckedSendable(backend)
        Task {
            // Serialize disconnect with a restart that has already reached
            // the core, so a late enable cannot undo the user's choice.
            let result = await Self.onCoreQueue {
                Result { try box.value.disableCloudSync(service) }
            }
            guard self.backend === backend else { return }
            if case .failure(let error) = result {
                errorMessage = error.userMessage
                if service.isFolder { scheduleICloudRestart() }
            }
            await updateSyncStatus()
        }
    }

    /// Folder sync over WebDAV or Nextcloud (SYN-19), or signing in again
    /// with a new app password. Turns sync on when it was off.
    func connectWebDav(_ credentials: WebDavCredentials) async -> SyncSetupResult {
        guard let backend else { return .failed }
        let box = UncheckedSendable(backend)
        webDavSetupNeedsHttps = false
        do {
            try await Task.detached(priority: .userInitiated) {
                _ = try box.value.enableWebDavSync(credentials)
            }.value
            await updateSyncStatus()
            AppSettings.shared.attach(backend)
            // No recovery code: it recovers from a server, and a cloud keeps no copy to
        // recover from (SYN-08). It is offered once a server is added.
            return .done(recoveryCode: nil)
        } catch {
            errorMessage = error.userMessage
            webDavSetupNeedsHttps = error.needsHttps
            return .failed
        }
    }

    /// Stops folder sync over WebDAV on this device; the folder stays.
    func disconnectWebDav() {
        guard let backend else { return }
        do {
            try backend.disableWebDavSync()
        } catch {
            errorMessage = error.userMessage
        }
        refreshSyncStatus()
    }
}
