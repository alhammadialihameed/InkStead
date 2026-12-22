// SPDX-License-Identifier: GPL-3.0-or-later

import LocalAuthentication
import SwiftUI
import UIKit

/// Settings › Sync and devices (flow 7, `design/sync.md`). With sync off:
/// "Sync is off", the ways to sync for a first device, then joining a library
/// from another device or restoring one with a recovery code. With
/// sync on (`SyncOnPage`): the status card, the devices with Revoke and Add
/// a device, and the options.
struct SyncSettingsView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @State private var showsAddDevice = false
    @State private var showsMoveServer = false
    @State private var selectedDevice: SyncDevice?
    @State private var revoking: SyncDevice?
    @State private var confirmsTurnOff = false
    @State private var isWorking = false
    /// Bumped by Restore defaults, so the switches read their values again.
    @State private var restored = 0

    var body: some View {
        let info = store.syncInfo
        Group {
            if info.secretsMissing {
                // ADR 0002: this device's keys are gone from the Keychain. With a server the recovery code brings it
                // back in; without one (SYN-08) there is nothing to restore from, so sync is turned off here and set
                // up again from another device.
                let withCode = info.restoresWithRecoveryCode
                List {
                    Section {
                        if LumenSync.isOn {
                            LumenSyncKeyMissingCard(withCode: withCode)
                        } else {
                        InkBanner(.warning, title: "This device's sync keys are missing",
                                  message: withCode
                                      ? LocalizedStringResource("Your notes are here as files. To sync this library again, restore it with your recovery code.")
                                      : LocalizedStringResource("Your notes are here as files. This library syncs without a server, so a recovery code cannot bring it back. Turn off sync here, then add this device again from one of your other devices."))
                            .listRowInsets(EdgeInsets())
                            .accessibilityIdentifier("sync.keysMissing")
                        }
                        if withCode {
                            NavigationLink {
                                RecoverLibraryView()
                            } label: {
                                Label("Restore with a recovery code", systemImage: "key")
                            }
                            .accessibilityIdentifier("sync.keysMissing.recover")
                        } else {
                            InkTapArea(role: .destructive, inList: true, action: { confirmsTurnOff = true }) {
                                Text("Turn off sync on this device")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(colors.danger)
                                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("sync.keysMissing.turnOff")
                        }
                    }
                    .lumenSyncRow()
                }
                .lumenSyncCanvas()
            } else if info.isEnabled {
                SyncOnPage(
                    info: info, devices: store.knownDevices, isWorking: isWorking,
                    onAddDevice: { showsAddDevice = true },
                    onRevoke: { revoking = $0 },
                    onTurnOff: { confirmsTurnOff = true },
                    onSelectDevice: { selectedDevice = $0 },
                    onMoveServer: {
                        if AppLockController.shared.allowsSensitiveUI { showsMoveServer = true }
                    },
                    onRestored: { restored += 1 }
                )
                .id(restored)
            } else {
                List { offSections }
                    .lumenSyncCanvas()
            }
        }
        .navigationTitle(Text("Sync and devices"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { DispatchQueue.main.async { Perf.end("open sync settings") } }
        // Read again when a device can have come or gone, and every 30 s for "last seen" over the same Wi-Fi (item 3):
        // not for every status, which changes with each change sent (#1230).
        .task(id: [info.isEnabled ? 1 : 0, info.deviceCount, info.lanPeers]) {
            while !Task.isCancelled {
                await loadDevices()
                try? await Task.sleep(for: .seconds(30))
            }
        }
        .refreshable {
            store.syncNow()
            await loadDevices()
        }
        .sheet(isPresented: $showsAddDevice) {
            AddDeviceView()
                .environment(store)
                .inkThemed()
        }
        .sheet(isPresented: AppLockController.shared.protectedPresentation($showsMoveServer, blocked: false)) {
            MoveSyncServerView()
                .environment(store)
                .inkThemed()
        }
        .sheet(item: $selectedDevice) { device in
            DeviceDetailsView(device: device) { revoking = $0 }
                .environment(store)
                .inkThemed()
        }
        // The dialog clears `revoking` (its isPresented) before Revoke runs, so Revoke keeps the device it was opened for.
        .inkAlert(
            Text(verbatim: L10n.tr("Revoke \(revoking?.name ?? "")?")),
            isPresented: Binding(get: { revoking != nil }, set: { if !$0 { revoking = nil } }),
            message: Text(verbatim: SyncRevokeWords.message(revoking?.name ?? "")),
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel),
                InkAlertAction(Text(verbatim: L10n.tr("Revoke \(revoking?.name ?? "")")), role: .destructive) { [revoking] in
                    if let revoking { revoke(revoking) }
                },
            ]
        )
        .inkAlert(
            Text("Turn off sync on this device?"),
            isPresented: $confirmsTurnOff,
            message: Text(verbatim: SyncRevokeWords.turnOffMessage),
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel),
                InkAlertAction(Text("Turn off sync"), role: .destructive) { store.disableSync() },
            ]
        )
        // Revoke and Turn off can fail while Settings is a sheet: the message shows on it.
        .storeErrorAlert(store)
    }

    // MARK: Off

    @ViewBuilder
    private var offSections: some View {
        Section {
            if LumenSync.isOn {
                LumenSyncOffCard()
            } else {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                Label {
                    Text("Sync is off")
                        .font(.headline)
                        .accessibilityIdentifier("sync.off")
                } icon: {
                    SyncHealthIcon(health: .off)
                }
                Text("Your notes are saved as files on this device. Turn on sync to have them on your other tablets and phones too, within a second of writing.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .padding(.vertical, Tokens.Spacing.s2)
            }
        }
        .lumenSyncRow()
        // design/sync.md: the ways to sync are on this page, as on Android and HarmonyOS.
        SyncMethodSections()
        Section {
            NavigationLink {
                JoinLibraryView()
            } label: {
                SyncJoinLine(title: "Join a library from another device",
                             detail: "Scan the code that Add a device shows there, or type six words",
                             systemImage: "qrcode.viewfinder")
            }
            .accessibilityIdentifier("sync.join")
            NavigationLink {
                JoinFromCloudView()
            } label: {
                Label("Join through your own cloud", systemImage: SyncWay.ownCloudSymbol)
            }
            .accessibilityIdentifier("sync.joinCloud")
            NavigationLink {
                RecoverLibraryView()
            } label: {
                SyncJoinLine(title: "Restore with a recovery code",
                             detail: "When you no longer have your other devices",
                             systemImage: "key")
            }
            .accessibilityIdentifier("sync.recover")
        } header: {
            Text("I use Inkstead on another device")
        }
        .lumenSyncRow()
    }

    // MARK: Actions

    private func loadDevices() async {
        guard let backend = store.backend, store.syncInfo.isEnabled else {
            store.knownDevices = []
            return
        }
        let list = await Task.detached(priority: .utility) { Perf.measure("devices") { (try? backend.devices()) ?? [] } }.value
        let ordered = SyncDevice.ordered(list)
        // Sync was turned off, or a newer read started, while this one ran.
        guard !Task.isCancelled, store.syncInfo.isEnabled else { return }
        // A read that failed keeps the last list.
        if !ordered.isEmpty, ordered != store.knownDevices { store.knownDevices = ordered }
    }

    private func revoke(_ device: SyncDevice) {
        Task {
            // SYN-08: confirmed with Face ID, Touch ID or the passcode.
            guard await DeviceOwner.confirm(reason: L10n.tr("Revoke \(device.name)")) else { return }
            guard let backend = store.backend else { return }
            isWorking = true
            defer { isWorking = false }
            let id = device.id
            do {
                try await Task.detached(priority: .userInitiated) { try backend.revokeDevice(id: id) }.value
                store.show(L10n.tr("\(device.name) revoked. Your other devices have a new key."))
            } catch {
                store.errorMessage = error.userMessage
            }
            await loadDevices()
        }
    }
}

/// The words of Revoke and Turn off sync (flow 7, `sync-revoke`, `sync-turn-off`).
enum SyncRevokeWords {
    /// What the device keeps and loses, and the Face ID step that follows.
    static func message(_ name: String) -> String {
        L10n.tr("\(name) keeps the notes it has, but gets no new changes and can't send any. Your other devices get a new key it does not have. If it connects again, it is offered to delete its copy. To use it again, add it as a new device.")
            + "\n\n" + L10n.tr("Revoke asks for Face ID or your passcode first.")
    }

    static var turnOffMessage: String {
        L10n.tr("Your notes stay here as files. Changes no longer reach your other devices, and theirs no longer reach this one.")
            + "\n\n" + L10n.tr("Your other devices keep syncing with each other. You can join again later with Add a device.")
    }
}

/// A way in for a device that joins: the title with a line that says when
/// to use it.
private struct SyncJoinLine: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let systemImage: String

    @Environment(\.inkColors) private var colors

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .foregroundStyle(colors.onSurface)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        } icon: {
            Image(systemName: systemImage)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Asks for Face ID, Touch ID or the passcode before something that can't
/// be undone. A device without a passcode can't confirm, so it passes.
enum DeviceOwner {
    /// Whether this device can check its owner at all (a passcode is set).
    static var canConfirm: Bool {
        var error: NSError?
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    @MainActor
    static func confirm(reason: String) async -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return true }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false
        }
    }
}
