// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Pure formatting helpers for Device details (SYN-07).
enum SyncDeviceDetailsFacts {
    static func joinedLabel(_ date: Date?) -> String {
        guard let date else { return L10n.tr("Unknown") }
        return date.formatted(
            .dateTime.year().month(.abbreviated).day().locale(AppSettings.shared.locale)
        )
    }

    static func statusLabel(_ details: SyncDeviceDetails) -> String {
        if details.isThisDevice {
            return details.platform == "ios" ? L10n.tr("This iPhone") : L10n.tr("This iPad")
        }
        return details.online ? L10n.tr("Online") : L10n.tr("Offline")
    }

    static func transportsLabel(_ transports: [SyncTransport]) -> String {
        let active = SyncTransport.allCases.filter { transports.contains($0) }
        guard !active.isEmpty else { return L10n.tr("None") }
        return active.map(\.label).joined(separator: " · ")
    }

    static func fingerprintGroups(_ fingerprint: String) -> [String] {
        fingerprint
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
            .filter { !$0.isEmpty }
    }
}

/// Settings › Sync and devices › Device details (SYN-07):
/// shows the device's grouped cryptographic fingerprint with a copy action,
/// platform, join date, last seen, transports, waiting items and status.
struct DeviceDetailsView: View {
    let device: SyncDevice
    var onRevoke: ((SyncDevice) -> Void)?

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    @State private var details: SyncDeviceDetails?
    @State private var copied = false

    private var effectiveDetails: SyncDeviceDetails {
        if let details { return details }
        return SyncDeviceDetails(
            id: device.id,
            name: device.name,
            platform: device.platform,
            lastSeenMs: device.lastSeenMs,
            isThisDevice: device.isThisDevice,
            fingerprint: device.fingerprint,
            joinedMs: device.joinedMs,
            transports: store.syncInfo.transports,
            pending: device.isThisDevice ? store.syncInfo.pending : 0,
            online: device.isRecent()
        )
    }

    var body: some View {
        let current = effectiveDetails
        NavigationStack {
            List {
                headerSection(current)
                fingerprintSection(current)
                factsSection(current)
                if !current.isThisDevice, let onRevoke {
                    Section {
                        InkTapArea(role: .destructive, inList: true) {
                            dismiss()
                            onRevoke(device)
                        } label: {
                            Label("Revoke device", systemImage: "xmark.shield")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(colors.danger)
                                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("sync.device.revoke")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(Text("Device details"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton("Done") { dismiss() }
                        .accessibilityIdentifier("sync.device.done")
                }
            }
            .task(id: device.id) {
                details = await store.deviceDetails(id: device.id)
            }
        }
    }

    private func headerSection(_ current: SyncDeviceDetails) -> some View {
        Section {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: current.systemImage)
                    .font(.title3)
                    .foregroundStyle(current.isThisDevice ? colors.onAccentContainer : colors.onSurfaceMuted)
                    .frame(width: 44, height: 44)
                    .background(
                        RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                            .fill(current.isThisDevice ? colors.accentContainer : colors.surfaceSunken) // selected-edge: marks this device icon tile, not a selection choice
                    )
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: current.name)
                        .font(.headline)
                        .foregroundStyle(colors.onSurface)
                        .accessibilityIdentifier("sync.device.name")
                    HStack(spacing: Tokens.Spacing.s1) {
                        Circle()
                            .fill(current.online || current.isThisDevice ? colors.success : colors.outlineStrong)
                            .frame(width: 7, height: 7)
                            .accessibilityHidden(true)
                        Text(verbatim: SyncDeviceDetailsFacts.statusLabel(current))
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .accessibilityIdentifier("sync.device.status")
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, Tokens.Spacing.s1)
            .accessibilityElement(children: .combine)
        }
    }

    private func fingerprintSection(_ current: SyncDeviceDetails) -> some View {
        Section {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                if current.fingerprint.isEmpty {
                    Text("Fingerprint unavailable")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                } else {
                    Text(verbatim: current.fingerprint)
                        .font(.body.monospaced().weight(.medium))
                        .foregroundStyle(colors.onSurface)
                        .textSelection(.enabled)
                        .environment(\.layoutDirection, .leftToRight)
                        .accessibilityIdentifier("sync.device.fingerprint")

                    InkButton(variant: .secondary) {
                        UIPasteboard.general.string = current.fingerprint
                        copied = true
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            copied = false
                        }
                    } label: {
                        Label(
                            copied ? LocalizedStringKey("Copied") : LocalizedStringKey("Copy fingerprint"),
                            systemImage: copied ? "checkmark" : "doc.on.doc"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("sync.device.copyFingerprint")
                }
            }
            .padding(.vertical, Tokens.Spacing.s1)
        } header: {
            Text("Device fingerprint")
        } footer: {
            Text("Compare this fingerprint on your other device to verify its identity.")
        }
    }

    private func factsSection(_ current: SyncDeviceDetails) -> some View {
        Section {
            SyncFactRow(title: L10n.tr("Platform"), value: current.platformName)
            SyncFactRow(title: L10n.tr("Added"), value: SyncDeviceDetailsFacts.joinedLabel(current.joined))
            SyncFactRow(
                title: L10n.tr("Last seen"),
                value: current.isThisDevice ? L10n.tr("Now") : SyncTime.relative(current.lastSeen)
            )
            SyncFactRow(title: L10n.tr("Status"), value: SyncDeviceDetailsFacts.statusLabel(current))
            SyncFactRow(
                title: L10n.tr("Syncs through"),
                value: SyncDeviceDetailsFacts.transportsLabel(current.transports)
            )
            SyncFactRow(title: L10n.tr("Waiting to send"), value: DiagnosticFacts.waiting(current.pending))
        } header: {
            Text("Details")
        }
    }
}
