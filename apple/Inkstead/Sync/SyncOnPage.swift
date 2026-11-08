// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Settings › Sync and devices with sync on (flow 7, `design/sync.md`):
/// "Change method" at the top, the status card with the devices diagram,
/// then Devices (this device first, the others with when they were last
/// seen and Revoke, Add a device) beside Options. Under each other in a
/// narrow sheet or at the accessibility text sizes.
struct SyncOnPage: View {
    let info: SyncInfo
    let devices: [SyncDevice]
    let isWorking: Bool
    let onAddDevice: () -> Void
    let onRevoke: (SyncDevice) -> Void
    let onTurnOff: () -> Void
    /// After Restore defaults, so the switches read their values again.
    var onRestored: () -> Void = {}

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0

    /// Devices beside Options; the settings sheet's page is about 600 wide.
    private var isWide: Bool { width >= 560 && !typeSize.isAccessibilitySize }
    /// The diagram beside the card's words on a wide page, under them on a
    /// narrower one, and not at all at the accessibility text sizes.
    private var diagram: SyncStatusCard.Diagram {
        if typeSize.isAccessibilitySize || width < 480 { return .none }
        return width >= 760 ? .beside : .below
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                HStack {
                    Spacer()
                    NavigationLink {
                        SyncWaysView()
                    } label: {
                        Text("Change method")
                    }
                    .buttonStyle(InkBarButtonStyle())
                    .accessibilityIdentifier("sync.changeMethod")
                }
                SyncStatusCard(info: info, devices: devices, diagram: diagram)
                if isWide {
                    HStack(alignment: .top, spacing: Tokens.Spacing.s4) {
                        devicesGroup.frame(maxWidth: .infinity)
                        optionsGroup.frame(maxWidth: .infinity)
                    }
                } else {
                    devicesGroup
                    optionsGroup
                }
                RestoreDefaultsButton(group: .sync, onRestored: onRestored)
            }
            .padding(.horizontal, Tokens.Spacing.s6)
            .padding(.bottom, Tokens.Spacing.s8)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(colors.surface)
    }

    // MARK: Devices

    private var devicesGroup: some View {
        SyncGroup(title: "Devices", footer: "Tap a device to revoke it, for example when it is lost or sold.") {
            ForEach(Array(devices.enumerated()), id: \.element.id) { index, device in
                if index > 0 { Divider().padding(.leading, 56) }
                if device.isThisDevice {
                    SyncDeviceLine(device: device)
                } else {
                    Menu {
                        Button(role: .destructive) { onRevoke(device) } label: {
                            Label("Revoke", systemImage: "xmark.shield")
                        }
                    } label: {
                        SyncDeviceLine(device: device, showsChevron: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(Text("Shows Revoke"))
                }
            }
            if !devices.isEmpty { Divider().padding(.leading, 56) }
            Button(action: onAddDevice) {
                HStack(spacing: Tokens.Spacing.s3) {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onAccentContainer)
                        .frame(width: 30, height: 30)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).fill(colors.accentContainer))
                    Text("Add a device")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.accent)
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .padding(.horizontal, Tokens.Spacing.s4)
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sync.addDevice")
        }
    }

    // MARK: Options

    private var optionsGroup: some View {
        SyncGroup(title: "Options", footer: nil) {
            SyncStopToggle()
            Divider().padding(.leading, Tokens.Spacing.s4)
            NavigationLink {
                RecoveryCodeView(mode: .reveal)
            } label: {
                SyncOptionLine(title: "Recovery code", detail: "For when you no longer have your other devices")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sync.recoveryCode")
            Divider().padding(.leading, Tokens.Spacing.s4)
            NavigationLink {
                DiagnosticsView()
            } label: {
                SyncOptionLine(title: "Diagnostics", detail: "Connection test, export a log without content")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sync.diagnostics")
            Divider().padding(.leading, Tokens.Spacing.s4)
            Button(role: .destructive, action: onTurnOff) {
                HStack {
                    Text("Turn off sync on this device")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(colors.danger)
                    Spacer()
                }
                .padding(.horizontal, Tokens.Spacing.s4)
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isWorking)
            .accessibilityIdentifier("sync.turnOff")
        }
    }
}

/// A labelled group of rows on a raised card, as the prototype's Devices
/// and Options.
private struct SyncGroup<Content: View>: View {
    let title: LocalizedStringKey
    let footer: LocalizedStringKey?
    @ViewBuilder let content: Content

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(title)
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(.leading, Tokens.Spacing.s1)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { content }
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline))
            if let footer {
                Text(footer)
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.horizontal, Tokens.Spacing.s1)
            }
        }
    }
}

/// A device in the Devices group: "This iPad" for this one, else the dot
/// and when it was last seen.
private struct SyncDeviceLine: View {
    let device: SyncDevice
    var showsChevron = false

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            DeviceRow(device: device, showsLastSeen: !device.isThisDevice)
            if device.isThisDevice {
                Text(verbatim: device.platform == "ios" ? L10n.tr("This iPhone") : L10n.tr("This iPad"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.accent)
            }
            if showsChevron {
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

private struct SyncOptionLine: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            Spacer()
            Image(systemName: "chevron.forward")
                .font(.caption.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// "Tell me when sync stops", with the permission asked when it is turned on.
private struct SyncStopToggle: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var isOn = SyncStopAlert.isEnabled

    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: { value in
            isOn = value
            if value {
                Task {
                    isOn = await SyncStopAlert.enable()
                    SyncStopAlert.update(store.syncInfo)
                }
            } else {
                SyncStopAlert.isEnabled = false
            }
        })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Tell me when sync stops")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                Text("After a day offline with unsent changes")
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .tint(colors.accent)
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .accessibilityIdentifier("sync.notifyStopped")
    }
}

// MARK: - Status card

/// The state as a badge with the last sync, the headline ("Your 4 devices
/// are in step"), the ways with "end-to-end encrypted", Sync now, and on a
/// wide page the devices diagram from the platforms the app knows.
struct SyncStatusCard: View {
    let info: SyncInfo
    let devices: [SyncDevice]
    let diagram: Diagram

    enum Diagram { case none, beside, below }

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(alignment: .center, spacing: Tokens.Spacing.s6) {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Tokens.Spacing.s2) { badge; lastSync }
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s1) { badge; lastSync }
                }
                Text(verbatim: SyncFacts.headline(info))
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("sync.status.headline")
                Text(verbatim: SyncFacts.encryptedLine(info))
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                Button {
                    store.syncNow()
                } label: {
                    Label("Sync now", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .disabled(info.phase == .offline && !info.isDirect)
                .padding(.top, Tokens.Spacing.s1)
                if diagram == .below, !devices.isEmpty {
                    DevicesDiagram(devices: devices)
                        .padding(.top, Tokens.Spacing.s2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if diagram == .beside, !devices.isEmpty {
                DevicesDiagram(devices: devices)
            }
        }
        .padding(Tokens.Spacing.s4)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline))
    }

    private var badge: some View {
        Label {
            Text(verbatim: info.health.title)
                .font(.caption.weight(.semibold))
        } icon: {
            Image(systemName: info.health.systemImage)
                .font(.caption)
        }
        .foregroundStyle(info.health.tint(colors))
        .padding(.horizontal, Tokens.Spacing.s2)
        .padding(.vertical, Tokens.Spacing.s1)
        .background(Capsule().fill(info.health.background(colors)))
        .accessibilityIdentifier("sync.status.badge")
    }

    /// "Last change from Galaxy Tab, 2 min ago" once another device's change
    /// arrived (Status A2), else when this device last synced.
    private var lastSync: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            if let line = SyncFacts.lastChange(info, devices: devices, now: context.date) {
                Text(verbatim: line)
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityIdentifier("sync.status.lastChange")
            } else {
                Text(verbatim: L10n.tr("Last sync: \(SyncTime.relative(info.lastSynced, now: context.date))"))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
    }
}

/// The devices as a row of tiles joined by dashed lines, with the mark
/// between this device and the others: the platforms the app knows.
struct DevicesDiagram: View {
    let devices: [SyncDevice]

    @Environment(\.inkColors) private var colors

    var body: some View {
        let shown = Array(SyncDevice.ordered(devices).prefix(4))
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, device in
                if index > 0 { dash }
                tile(device)
                if index == 0 {
                    dash
                    VStack(spacing: Tokens.Spacing.s1) {
                        BrandMark()
                            .frame(height: 26)
                            .frame(width: 48, height: 48)
                            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.accentContainer))
                        Text(verbatim: " ").font(.caption2)
                    }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: shown.map(\.platformName).joined(separator: ", ")))
        .accessibilityIdentifier("sync.status.diagram")
    }

    private func tile(_ device: SyncDevice) -> some View {
        VStack(spacing: Tokens.Spacing.s1) {
            Image(systemName: device.systemImage)
                .font(.body)
                .foregroundStyle(device.isThisDevice ? colors.onAccentContainer : colors.onSurfaceMuted)
                .frame(width: 40, height: 40)
                .background(
                    RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                        .fill(device.isThisDevice ? colors.accentContainer : colors.surfaceSunken)
                )
                .padding(.vertical, 4)
            Text(verbatim: device.platformName)
                .font(.caption2)
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(1)
                .fixedSize()
        }
    }

    private var dash: some View {
        Line()
            .stroke(colors.outlineStrong, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
            .frame(width: 28, height: 1)
            .padding(.top, 24)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            return path
        }
    }
}

// MARK: - Change method

/// "Change method": the ways this library syncs, each with its own switch
/// or Disconnect, and the clouds that can be added (`design/sync.md`).
struct SyncWaysView: View {
    var body: some View {
        List {
            LanSyncSection()
            CloudSyncSection()
            WebDavSyncSection()
        }
        .navigationTitle(Text("Change method"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
