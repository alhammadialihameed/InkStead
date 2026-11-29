// SPDX-License-Identifier: GPL-3.0-or-later

import Combine
import SwiftUI
import UIKit

// The parts of Sync and devices for the other ways to sync, with sync on:
// the same Wi-Fi with the devices seen there (SYN-09), and the person's own
// cloud (SYN-29). Also the small icons on the status card that show which
// ways are active.

/// "Same Wi-Fi": the switch, the devices nearby, and a hint when iOS keeps
/// the app off the local network.
struct LanSyncSection: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.openURL) private var openURL

    @State private var isOn = LanPreference.isEnabled
    @State private var peers: [LanDevice] = []
    @State private var accessDenied = LanAccess.isDenied

    var body: some View {
        let info = store.syncInfo
        Section {
            InkToggle(isOn: $isOn) {
                Label("Sync directly on the same Wi-Fi", systemImage: "wifi")
            }
            .accessibilityIdentifier("sync.lan.toggle")
            .onChange(of: isOn) { _, value in
                store.setLanEnabled(value)
            }
            .task(id: info) { await loadPeers() }
            .onReceive(NotificationCenter.default.publisher(for: LanAccess.changed).receive(on: RunLoop.main)) { _ in
                accessDenied = LanAccess.isDenied
            }

            if isOn {
                if accessDenied {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        Label {
                            Text("Inkstead can't see your local network. Allow Local Network for Inkstead in the Settings app.")
                                .font(.footnote)
                        } icon: {
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundStyle(colors.warning)
                        }
                        InkButton("Open Settings", variant: .quiet) {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                    .padding(.vertical, Tokens.Spacing.s1)
                } else if peers.isEmpty {
                    Text("No other device on this network right now")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                } else {
                    ForEach(peers) { peer in
                        LanPeerRow(peer: peer)
                    }
                }
            }
        } header: {
            Text("Same Wi-Fi")
        } footer: {
            Text("Devices on the same network exchange changes directly, encrypted, also without internet. Other people on the network can't tell which devices are yours.")
        }
    }

    private func loadPeers() async {
        guard let backend = store.backend, isOn else {
            peers = []
            return
        }
        let list = await Task.detached(priority: .utility) { Perf.measure("lanPeers") { backend.lanPeers() } }.value
        // The core lists every other device in the library; only the connected ones are on
        // this network now. The rest, old pairings included, are not "nearby".
        peers = LanDevice.nearby(list)
    }
}

extension LanDevice {
    /// The devices with an open LAN session, by name.
    static func nearby(_ list: [LanDevice]) -> [LanDevice] {
        list.filter(\.connected).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

struct LanPeerRow: View {
    let peer: LanDevice

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: "wifi")
                .font(.body)
                .foregroundStyle(peer.connected ? colors.accent : colors.onSurfaceMuted)
                .frame(width: 28)
                .accessibilityHidden(true)
            Text(verbatim: peer.name)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(colors.onSurface)
                .lineLimit(wrappingAtLargeSizes: 1)
            Spacer(minLength: Tokens.Spacing.s2)
            Text(peer.connected ? LocalizedStringKey("Connected") : LocalizedStringKey("Nearby"))
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Your own cloud": the providers this library syncs through, with
/// Disconnect, and the ones that can be added.
struct CloudSyncSection: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @State private var disconnecting: CloudService?

    var body: some View {
        let active = Set(store.syncInfo.clouds)
        Section {
            ForEach(CloudService.allCases) { service in
                if active.contains(service) {
                    HStack(spacing: Tokens.Spacing.s3) {
                        Image(systemName: service.transport.symbol)
                            .font(.body)
                            .foregroundStyle(colors.accent)
                            .frame(width: 28)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: service.name)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(colors.onSurface)
                            Text(verbatim: service.folderPath)
                                .font(.caption)
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                        Spacer(minLength: Tokens.Spacing.s2)
                        InkButton("Disconnect", variant: .quietDanger, role: .destructive) { disconnecting = service }
                    }
                    .accessibilityElement(children: .contain)
                    .inkAlert(
                        Text(verbatim: L10n.tr("Stop syncing through \(service.name)?")),
                        isPresented: Binding(get: { disconnecting == service }, set: { if !$0 { disconnecting = nil } }),
                        message: Text("This device stops using the folder. Your other devices keep syncing through it, and your notes stay here."),
                        actions: [
                            InkAlertAction(Text("Cancel"), role: .cancel),
                            InkAlertAction(Text("Disconnect"), role: .destructive) { store.disconnectCloud(service) },
                        ]
                    )
                } else {
                    NavigationLink {
                        CloudSyncSetupView(service: service)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Label {
                                Text(verbatim: L10n.tr("Use your \(service.name)"))
                            } icon: {
                                Image(systemName: service.transport.symbol)
                            }
                            if !service.isConfigured {
                                Text(verbatim: service.unavailableText)
                                    .font(.caption)
                                    .foregroundStyle(colors.onSurfaceMuted)
                            }
                        }
                    }
                    .disabled(!service.isConfigured)
                    .accessibilityIdentifier("sync.cloud.\(service.rawValue)")
                }
            }
        } header: {
            Text("Your own cloud")
        } footer: {
            Text("Free sync through storage you already have. Changes arrive within a few seconds. Only encrypted pieces are stored there.")
        }
    }
}

extension SyncTransport {
    /// One symbol per way, wherever the app shows it: iCloud's own symbol
    /// for iCloud only, a plain cloud for the person's own cloud (Google
    /// Drive, OneDrive, Dropbox), the rack for a server, Wi-Fi for the
    /// same network.
    var symbol: String {
        switch self {
        case .server, .webDav: "server.rack"
        case .lan: "wifi"
        case .iCloud: "icloud"
        case .googleDrive, .oneDrive, .dropbox: SyncWay.ownCloudSymbol
        }
    }
}

extension SyncWay {
    /// "Your own cloud", the same in the first run and in Settings.
    static let ownCloudSymbol = "cloud"
}

/// The active ways to sync as small icons, for the status card.
struct TransportBadges: View {
    let transports: [SyncTransport]

    @Environment(\.inkColors) private var colors

    var body: some View {
        let shown = SyncTransport.allCases.filter { transports.contains($0) }
        if !shown.isEmpty {
            HStack(spacing: Tokens.Spacing.s1) {
                ForEach(shown, id: \.self) { transport in
                    Image(systemName: transport.symbol)
                        .font(.caption2)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: L10n.tr("Through \(shown.map(\.label).joined(separator: ", "))")))
        }
    }
}
