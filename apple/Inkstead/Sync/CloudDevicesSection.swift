// SPDX-License-Identifier: GPL-3.0-or-later

import InkDesign
import SwiftUI

/// Settings › Sync and devices for a library in a cloud folder (#176), in
/// place of "Sync is off": how the library syncs, the devices that use it
/// with when each last synced (as the sync device list draws them, flow 7),
/// and Add a device, which explains the iCloud path. No screen was drawn for
/// this; it follows the device list and the platform's list look.
struct CloudDevicesSections: View {
    let place: CloudDevicesModel.Place
    let devices: [CloudFolderDevice]
    let onAddDevice: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                Label {
                    Text(verbatim: CloudDevicesModel.title(place))
                        .font(.headline)
                } icon: {
                    Image(systemName: place.isICloud ? "icloud" : "folder")
                        .foregroundStyle(colors.onAccentContainer)
                        .frame(width: 30, height: 30)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).fill(colors.accentContainer))
                        .accessibilityHidden(true)
                }
                Text(verbatim: CloudDevicesModel.detail(place))
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .padding(.vertical, Tokens.Spacing.s2)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("sync.cloud.status")
        }
        Section {
            ForEach(devices) { device in
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    CloudDeviceRow(row: CloudDevicesModel.row(device, now: context.date))
                }
            }
            InkButton(CD.tr("Add a device"), systemImage: "plus", variant: .quiet, action: onAddDevice)
                .accessibilityIdentifier("sync.cloud.addDevice")
        } header: {
            Text(verbatim: CD.tr("Devices"))
        }
    }
}

/// One device: its platform's icon, its name and when it last synced.
private struct CloudDeviceRow: View {
    let row: CloudDevicesModel.Row

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: row.systemImage)
                .font(.subheadline)
                .foregroundStyle(row.isThisDevice ? colors.onAccentContainer : colors.onSurfaceMuted)
                .frame(width: 30, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                        .fill(row.isThisDevice ? colors.accentContainer : colors.surfaceSunken)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: row.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(wrappingAtLargeSizes: 1)
                Text(verbatim: row.status)
                    .font(.caption)
                    .foregroundStyle(row.isThisDevice ? colors.accent : colors.onSurfaceMuted)
            }
            Spacer(minLength: 0)
        }
        // 44 pt at least (HIG); the sync device list's rows are 52.
        .frame(minHeight: 52)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: row.accessibilityLabel))
        .accessibilityIdentifier("sync.cloud.device")
    }
}

/// Add a device for a library in a cloud folder: the steps on the other
/// device, when changes arrive, and for iCloud Drive what an Android or
/// HarmonyOS device does instead, with a link to the ways to sync.
struct CloudAddDeviceSheet: View {
    let place: CloudDevicesModel.Place

    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Array(CloudDevicesModel.numbered(CloudDevicesModel.steps(place)).enumerated()), id: \.offset) { _, step in
                        Text(verbatim: step)
                            .foregroundStyle(colors.onSurface)
                            .padding(.vertical, Tokens.Spacing.s1)
                    }
                } header: {
                    Text(verbatim: CloudDevicesModel.intro(place))
                } footer: {
                    Text(verbatim: CloudDevicesModel.timing(place))
                }
                .accessibilityIdentifier("sync.cloud.steps")
                if let other = CloudDevicesModel.otherPlatforms(place) {
                    Section {
                        Text(verbatim: other)
                            .foregroundStyle(colors.onSurface)
                        NavigationLink {
                            List { SyncMethodSections() }
                                .navigationTitle(Text(verbatim: CD.tr("Ways to sync")))
                                .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            Text(verbatim: CD.tr("See the ways to sync"))
                                .foregroundStyle(colors.accent)
                        }
                        .accessibilityIdentifier("sync.cloud.ways")
                    } header: {
                        Text(verbatim: CD.tr("Android and HarmonyOS"))
                    }
                }
            }
            .navigationTitle(Text(verbatim: CD.tr("Add a device")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkButton(CD.tr("Done"), variant: .quiet) { dismiss() }
                        .accessibilityIdentifier("sync.cloud.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
