// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Sync and devices › a device (flow 7 `device-this`, `device-other`, the owner's kept rows): what it is, since
/// when it is here, how it syncs, what waits for it, and the fingerprint to compare with the device itself.
struct SyncDeviceDetail: View {
    let device: SyncDevice
    /// Nil for this device, which can't revoke itself.
    let onRevoke: (() -> Void)?

    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: device.name)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                    Text(verbatim: statusLine)
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .padding(.vertical, Tokens.Spacing.s1)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("device.header")
            }
            Section {
                SyncFactRow(title: KeptSyncL10n.tr("Kind"), value: Self.kind(device.platform))
                if let joinedMs = device.joinedMs {
                    SyncFactRow(title: KeptSyncL10n.tr("Joined"),
                                value: Date(timeIntervalSince1970: Double(joinedMs) / 1000).formatted(.dateTime.day().month(.abbreviated)))
                }
                if let ways = device.syncsThrough, !ways.isEmpty {
                    SyncFactRow(title: KeptSyncL10n.tr("Syncs through"), value: ways)
                }
                if !device.isThisDevice, let waiting = device.waitingChanges {
                    SyncFactRow(title: KeptSyncL10n.tr("Waiting to send to it"),
                                value: waiting == 0 ? KeptSyncL10n.tr("Nothing") : KeptSyncL10n.format("%@ changes", L10n.number(waiting)))
                }
            } header: {
                Text(keptSync: "Device")
            }
            if let fingerprint = device.fingerprint, !fingerprint.isEmpty {
                Section {
                    Text(verbatim: fingerprint)
                        .font(.body.monospaced())
                        .foregroundStyle(colors.onSurface)
                        .textSelection(.enabled)
                        .environment(\.layoutDirection, .leftToRight)
                        .accessibilityIdentifier("device.fingerprint")
                } header: {
                    Text(keptSync: "Fingerprint")
                } footer: {
                    Text(keptSync: "The same letters show on that device in Settings › Sync and devices › This device. If they differ, revoke it.")
                }
            }
            if let onRevoke {
                Section {
                    InkButton(variant: .secondary, role: .destructive) {
                        dismiss()
                        onRevoke()
                    } label: {
                        Text(verbatim: KeptSyncL10n.format("Revoke %@…", device.name))
                    }
                    .accessibilityIdentifier("device.revoke")
                } footer: {
                    Text(keptSync: "Revoking stops it from getting new changes. It keeps what it already has.")
                }
            }
        }
        .navigationTitle(Text(verbatim: device.name))
        .navigationBarTitleDisplayMode(.inline)
    }

    /// "In step · This iPad", "Offline · 3 days ago".
    private var statusLine: String {
        if device.isThisDevice {
            return KeptSyncL10n.tr("In step") + " · " + (device.platform == "ios" ? L10n.tr("This iPhone") : L10n.tr("This iPad"))
        }
        return SyncTime.relative(Date(timeIntervalSince1970: Double(device.lastSeenMs) / 1000))
    }

    /// The core's platform word as people say it.
    static func kind(_ platform: String) -> String {
        switch platform.lowercased() {
        case "ios": "iPhone"
        case "ipados": "iPad"
        case "android": "Android"
        case "harmonyos": "HarmonyOS"
        case "macos": "Mac"
        default: platform
        }
    }
}
