// SPDX-License-Identifier: GPL-3.0-or-later

import LocalAuthentication
import SwiftUI
import UIKit

/// Settings › Sync and devices (flow 7). With sync off: turn it on, join a
/// library from another device, or restore one with a recovery code. With
/// sync on: the status, the devices with Revoke, Add a device, the recovery
/// code, diagnostics, and turning sync off on this device.
struct SyncSettingsView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @State private var devices: [SyncDevice] = []
    @State private var showsAddDevice = false
    @State private var revoking: SyncDevice?
    @State private var confirmsTurnOff = false
    @State private var isWorking = false

    var body: some View {
        let info = store.syncInfo
        List {
            if info.isEnabled {
                enabledSections(info)
            } else {
                offSections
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
        } footer: {
            Text("Everything is end-to-end encrypted before it leaves this device. The server only stores locked pieces.")
        }
        Section {
            NavigationLink {
                ChooseSyncView()
            } label: {
                Label("Turn on sync", systemImage: "arrow.triangle.2.circlepath")
            }
            .accessibilityIdentifier("sync.turnOn")
        } header: {
            Text("This is my first device")
        } footer: {
            Text("Through your own cloud, your own server, or only on the same Wi-Fi. All free.")
        }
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

    // MARK: On

    @ViewBuilder
    private func enabledSections(_ info: SyncInfo) -> some View {
        Section {
            HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                SyncHealthIcon(health: info.health, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: info.health.title)
                        .font(.headline)
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text(verbatim: L10n.tr("Last sync: \(SyncTime.relative(info.lastSynced, now: context.date))"))
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    Text(verbatim: info.health.detail(deviceCount: info.deviceCount))
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                    if let host = info.serverHost {
                        Text(verbatim: L10n.tr("\(host) · end-to-end encrypted"))
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    if let ways = info.transportSummary {
                        Text(verbatim: L10n.tr("Through \(ways)"))
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                }
            }
            .padding(.vertical, Tokens.Spacing.s1)
            .accessibilityElement(children: .combine)
            Button {
                store.syncNow()
            } label: {
                Label("Sync now", systemImage: "arrow.clockwise")
            }
            .disabled(info.phase == .offline && !info.isDirect)
        }

        LanSyncSection()
        CloudSyncSection()

        Section {
            ForEach(devices) { device in
                DeviceRow(device: device)
                    .swipeActions {
                        if !device.isThisDevice {
                            Button("Revoke", role: .destructive) { revoking = device }
                        }
                    }
                    .contextMenu {
                        if !device.isThisDevice {
                            Button(role: .destructive) { revoking = device } label: {
                                Label("Revoke", systemImage: "xmark.shield")
                            }
                        }
                    }
            }
            Button {
                showsAddDevice = true
            } label: {
                Label("Add a device", systemImage: "plus")
            }
            .accessibilityIdentifier("sync.addDevice")
        } header: {
            Text("Devices")
        } footer: {
            Text("Swipe a device to revoke it, for example when it is lost or sold.")
        }

        Section {
            NavigationLink {
                RecoveryCodeView(mode: .reveal)
            } label: {
                Label("Recovery code", systemImage: "key")
            }
            NavigationLink {
                DiagnosticsView()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Diagnostics", systemImage: "stethoscope")
                    Text("Connection test, and a log without content")
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
        }

        Section {
            Button(role: .destructive) {
                confirmsTurnOff = true
            } label: {
                Label("Turn off sync on this device", systemImage: "icloud.slash")
            }
            .disabled(isWorking)
        }
    }

    // MARK: Actions

    private func loadDevices() async {
        guard let backend = store.backend, store.syncInfo.isEnabled else {
            devices = []
            return
        }
        let list = await Task.detached(priority: .utility) { Perf.measure("devices") { (try? backend.devices()) ?? [] } }.value
        devices = list.sorted { a, b in
            if a.isThisDevice != b.isThisDevice { return a.isThisDevice }
            return a.lastSeenMs > b.lastSeenMs
        }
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
