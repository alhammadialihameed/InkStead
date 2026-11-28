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

    @State private var devices: [SyncDevice] = []
    @State private var showsAddDevice = false
    @State private var revoking: SyncDevice?
    @State private var confirmsTurnOff = false
    @State private var isWorking = false
    /// Bumped by Restore defaults, so the switches read their values again.
    @State private var restored = 0

    var body: some View {
        let info = store.syncInfo
        Group {
            if info.secretsMissing {
                // ADR 0002: this device's keys are gone from the Keychain; the recovery code brings it back in.
                List {
                    Section {
                        InkBanner(.warning, title: "This device's sync keys are missing",
                                  message: "Your notes are here as files. To sync this library again, restore it with your recovery code.")
                            .listRowInsets(EdgeInsets())
                            .accessibilityIdentifier("sync.keysMissing")
                        NavigationLink {
                            RecoverLibraryView()
                        } label: {
                            Label("Restore with a recovery code", systemImage: "key")
                        }
                        .accessibilityIdentifier("sync.keysMissing.recover")
                    }
                }
            } else if info.isEnabled {
                SyncOnPage(
                    info: info, devices: devices, isWorking: isWorking,
                    onAddDevice: { showsAddDevice = true },
                    onRevoke: { revoking = $0 },
                    onTurnOff: { confirmsTurnOff = true },
                    onRestored: { restored += 1 }
                )
                .id(restored)
            } else {
                List { offSections }
            }
        }
        .navigationTitle(Text("Sync and devices"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { DispatchQueue.main.async { Perf.end("open sync settings") } }
        .task(id: info) {
            // Also every 30 s, for "last seen" over the same Wi-Fi (item 3).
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
        // The dialog clears `revoking` (its isPresented) before Revoke runs, so Revoke keeps the device it was opened for.
        .inkAlert(
            Text(verbatim: L10n.tr("Revoke \(revoking?.name ?? "")?")),
            isPresented: Binding(get: { revoking != nil }, set: { if !$0 { revoking = nil } }),
            message: Text("It can no longer send or receive changes, and new changes use a new key it does not have. Its own copy stays on it; if it connects again, it is offered to delete it."),
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel),
                InkAlertAction(Text("Revoke"), role: .destructive) { [revoking] in
                    if let revoking { revoke(revoking) }
                },
            ]
        )
        .inkAlert(
            Text("Turn off sync on this device?"),
            isPresented: $confirmsTurnOff,
            message: Text("Your notes stay here as files. Changes no longer reach your other devices, and theirs no longer reach this one."),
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
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                Label {
                    Text("Sync is off")
                        .font(.headline)
                } icon: {
                    SyncHealthIcon(health: .off)
                }
                Text("Your notes are saved as files on this device. Turn on sync to have them on your other tablets and phones too, within a second of writing.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .padding(.vertical, Tokens.Spacing.s2)
        }
        // design/sync.md: the ways to sync are on this page, as on Android and HarmonyOS.
        SyncMethodSections()
        Section {
            NavigationLink {
                JoinLibraryView()
            } label: {
                Label("Join a library from another device", systemImage: "qrcode.viewfinder")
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
                Label("Restore with a recovery code", systemImage: "key")
            }
            .accessibilityIdentifier("sync.recover")
        } header: {
            Text("I use Inkstead on another device")
        }
    }

    // MARK: Actions

    private func loadDevices() async {
        guard let backend = store.backend, store.syncInfo.isEnabled else {
            devices = []
            return
        }
        let list = await Task.detached(priority: .utility) { Perf.measure("devices") { (try? backend.devices()) ?? [] } }.value
        devices = SyncDevice.ordered(list)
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
                store.show(L10n.tr("\(device.name) can no longer sync"))
            } catch {
                store.errorMessage = error.userMessage
            }
            await loadDevices()
        }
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
