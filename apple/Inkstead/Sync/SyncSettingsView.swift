// SPDX-License-Identifier: GPL-3.0-or-later

import LocalAuthentication
import SwiftUI
import UIKit

/// Settings › Sync and devices (flow 7, `design/sync.md`). With sync off:
/// "Sync is off", the ways to sync for a first device, then joining a library
/// from another device or restoring one with a recovery code; for a library
/// in iCloud Drive or another cloud folder, its devices and how to add one
/// in place of "Sync is off" (#176). With
/// sync on (`SyncOnPage`): the status card, the devices with Revoke and Add
/// a device, and the options.
struct SyncSettingsView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @State private var devices: [SyncDevice] = []
    @State private var showsAddDevice = false
    /// A library in a cloud folder (#176): the devices that write to it.
    @State private var cloudDevices: [CloudFolderDevice] = []
    @State private var showsCloudAddDevice = false
    @State private var revoking: SyncDevice?
    @State private var confirmsTurnOff = false
    @State private var isWorking = false
    /// Bumped by Restore defaults, so the switches read their values again.
    @State private var restored = 0

    var body: some View {
        let info = store.syncInfo
        Group {
            if info.isEnabled {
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
        .task(id: store.cloudFolderScans) {
            // When the page appears and after each scan of the folder.
            await loadCloudDevices()
        }
        .refreshable {
            store.syncNow()
            store.checkFolderNow()
            await loadDevices()
        }
        .sheet(isPresented: $showsAddDevice) {
            AddDeviceView()
                .environment(store)
                .inkThemed()
        }
        .sheet(isPresented: $showsCloudAddDevice) {
            if let place = cloudPlace {
                CloudAddDeviceSheet(place: place)
                    .environment(store)
                    .inkThemed()
            }
        }
        .confirmationDialog(
            Text(verbatim: L10n.tr("Revoke \(revoking?.name ?? "")?")),
            isPresented: Binding(get: { revoking != nil }, set: { if !$0 { revoking = nil } }),
            titleVisibility: .visible,
            presenting: revoking
        ) { device in
            Button("Revoke", role: .destructive) { revoke(device) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("It can no longer send or receive changes, and new changes use a new key it does not have. Its own copy stays on it; if it connects again, it is offered to delete it.")
        }
        .confirmationDialog(
            Text("Turn off sync on this device?"),
            isPresented: $confirmsTurnOff,
            titleVisibility: .visible
        ) {
            Button("Turn off sync", role: .destructive) { store.disableSync() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your notes stay here as files. Changes no longer reach your other devices, and theirs no longer reach this one.")
        }
    }

    // MARK: Off

    @ViewBuilder
    private var offSections: some View {
        if let place = cloudPlace {
            // #176: a library in iCloud Drive or another cloud folder.
            CloudDevicesSections(place: place, devices: cloudDevices) { showsCloudAddDevice = true }
        } else {
            syncOffSection
        }
        // design/sync.md: the ways to sync are on this page, as on Android and HarmonyOS.
        SyncMethodSections()
        joinSections
    }

    /// The folder of a library in cloud folder mode; nil otherwise.
    private var cloudPlace: CloudDevicesModel.Place? {
        store.cloudFolderInfo != nil ? CloudDevicesModel.Place.current : nil
    }

    private var syncOffSection: some View {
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
    }

    private var joinSections: some View {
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
                Label("Join through your own cloud", systemImage: "externaldrive.connected.to.line.below")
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

    /// The devices on the library's cloud folder (#176), this device first.
    /// Tells the folder this device's name first, in case it changed.
    private func loadCloudDevices() async {
        guard let folder = store.backend?.cloudFolder, cloudPlace != nil else {
            cloudDevices = []
            return
        }
        let name = SyncIdentity.deviceName
        let platform = SyncIdentity.platform
        let box = UncheckedSendable(folder)
        let list = await Task.detached(priority: .utility) {
            try? box.value.setDeviceInfo(name: name, platform: platform)
            return (try? box.value.cloudDevices()) ?? []
        }.value
        cloudDevices = list
    }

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
