// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Settings › Sync and devices with sync on (flow 7, `design/sync.md`):
/// a grouped list like the page with sync off: the status card with the
/// devices diagram, then Devices (this device first, the others with when
/// they were last seen, Revoke by swiping or touching and holding, Add a
/// device) and Options. "Change method" is in the navigation bar.
struct SyncOnPage: View {
    let info: SyncInfo
    let devices: [SyncDevice]
    let isWorking: Bool
    let onAddDevice: () -> Void
    let onRevoke: (SyncDevice) -> Void
    let onTurnOff: () -> Void
    var onSelectDevice: (SyncDevice) -> Void = { _ in }
    var onMoveServer: () -> Void = {}
    /// After Restore defaults, so the switches read their values again.
    var onRestored: () -> Void = {}

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0
    /// The question about a waiting device, opened from its row under Devices.
    @State private var answersWaiting = false

    /// The diagram beside the card's words on a wide page, under them on a
    /// narrower one, and not at all at the accessibility text sizes.
    private var diagram: SyncStatusCard.Diagram {
        if typeSize.isAccessibilitySize || width < 480 { return .none }
        return width >= 760 ? .beside : .below
    }

    var body: some View {
        List {
            Section {
                // Lumen (LumenFlags.sync): the board's status card; Sync now and Add a device are the same actions.
                if LumenSync.isOn {
                    LumenSyncStatusCard(info: info, devices: devices, onSyncNow: { store.syncNow() }, onAddDevice: onAddDevice)
                } else {
                    SyncStatusCard(info: info, devices: devices, diagram: diagram)
                }
            }
            .modifier(LumenSyncRow(healthy: info.health == .upToDate))
            devicesSection
                .lumenSyncRow()
            if LumenSync.isOn {
                methodsSection.lumenSyncRow()
            }
            optionsSection
                .lumenSyncRow()
            Section {
                RestoreDefaultsButton(group: .sync, onRestored: onRestored)
            }
            .lumenSyncRow()
        }
        .listStyle(.insetGrouped)
        .lumenSyncCanvas()
        // On the List, not on the Devices section: a sheet on a section inside a List is not presented (K6: the
        // Waiting for you row opened nothing, on the iPhone and the iPad).
        .sheet(isPresented: AppLockController.shared.protectedPresentation($answersWaiting, blocked: false)) {
            AddDeviceView(answersOnly: true)
                .environment(store)
                .inkThemed()
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink {
                    SyncWaysView()
                } label: {
                    Text("Change method")
                }
                .accessibilityIdentifier("sync.changeMethod")
            }
        }
    }

    // MARK: Devices

    private var devicesSection: some View {
        Section {
            // A device that asked to join and waits for a yes: here too, so a question that came while the app was
            // away or was closed without an answer isn't missed (provisional wording, waiting for Ali).
            if AppLockController.shared.allowsSensitiveUI, let request = store.pairingRequest {
                InkTapArea(inList: true) {
                    if AppLockController.shared.allowsSensitiveUI { answersWaiting = true }
                } label: {
                    HStack(spacing: Tokens.Spacing.s3) {
                        Image(systemName: "person.crop.circle.badge.questionmark")
                            .foregroundStyle(colors.accent)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Waiting for you")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(colors.accent)
                            Text(verbatim: L10n.tr("\(request.deviceName) wants to join"))
                                .font(.subheadline)
                                .foregroundStyle(colors.onSurface)
                        }
                        Spacer(minLength: Tokens.Spacing.s2)
                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(colors.onSurfaceMuted)
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("sync.waitingDevice")
            }
            ForEach(devices) { device in
                if device.isThisDevice {
                    InkTapArea(inList: true) { onSelectDevice(device) } label: {
                        SyncDeviceLine(device: device)
                    }
                    .accessibilityIdentifier("sync.device.row.\(device.id)")
                } else {
                    InkTapArea(inList: true) { onSelectDevice(device) } label: {
                        SyncDeviceLine(device: device)
                    }
                    .accessibilityIdentifier("sync.device.row.\(device.id)")
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        InkBarButton(role: .destructive) { onRevoke(device) } label: {
                            Label("Revoke", systemImage: "xmark.shield")
                        }
                    }
                    .contextMenu {
                        InkMenuItemButton(role: .destructive) { onRevoke(device) } label: {
                            Label("Revoke", systemImage: "xmark.shield")
                        }
                    }
                }
            }
            if info.canAddDevice {
                InkTapArea(inList: true, action: onAddDevice) {
                    if LumenSync.isOn {
                        LumenAddDeviceLabel()
                    } else {
                        Label {
                            Text("Add a device")
                                .foregroundStyle(colors.accent)
                        } icon: {
                            Image(systemName: "plus")
                                .foregroundStyle(colors.accent)
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                }
                .accessibilityIdentifier("sync.addDevice")
            }
        } header: {
            if LumenSync.isOn {
                HStack {
                    Text("Devices")
                    Text(verbatim: L10n.number(max(devices.count, info.deviceCount))).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("sync.deviceCount")
            } else {
                Text("Devices")
            }
        } footer: {
            if let alone = SyncDeviceWords.onlyThisDevice(devices) {
                Text(verbatim: alone)
                    .accessibilityIdentifier("sync.onlyThisDevice")
            } else {
                Text("Swipe a device or touch and hold it to revoke it, for example when it is lost or sold.")
            }
        }
    }

    // MARK: Options

    private var methodsSection: some View {
        let routes = LumenSync.routes(info)
        return Section {
            ForEach(routes, id: \.self) { route in
                let hue: LumenTileHue = route == .lan ? .teal : (route == .server ? .slate : .cobalt)
                HStack(spacing: 12) {
                    LumenSettingsTile(route.systemImage, hue: hue)
                    Text(verbatim: route.label)
                    Spacer()
                    Text(verbatim: DL.tr("On")).font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                }
                .frame(minHeight: 44)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("sync.method." + route.rawValue)
            }
            NavigationLink { SyncWaysView() } label: {
                Label("Change method", systemImage: "slider.horizontal.3")
            }
            .accessibilityIdentifier("sync.methods.change")
        } header: {
            Text(verbatim: LumenSyncStrings.tr("How your devices sync"))
        }
    }

    private var optionsSection: some View {
        Section {
            SyncStopToggle()
            // Without a server no copy is kept to recover from, so there is no recovery code to show.
            if info.offersRecoveryCode {
                NavigationLink {
                    RecoveryCodeView(mode: .reveal)
                } label: {
                    SyncOptionLine(title: "Recovery code", detail: "For when you no longer have your other devices")
                }
                .accessibilityIdentifier("sync.recoveryCode")
            }
            // A device that started its own library first still joins the one on the other device: its notes
            // come along in a folder (LibrarySwitch), as when sync is off.
            NavigationLink {
                JoinLibraryView()
            } label: {
                SyncOptionLine(title: "Join a library from another device",
                               detail: "Switch to the library on your other device. Your notes here are kept.")
            }
            .disabled(isWorking)
            .accessibilityIdentifier("sync.join")
            NavigationLink {
                DiagnosticsView()
            } label: {
                SyncOptionLine(title: "Diagnostics", detail: "Connection test, recent notices, export a log")
            }
            .accessibilityIdentifier("sync.diagnostics")
            if AppLockController.shared.allowsSensitiveUI {
                InkTapArea(inList: true, action: onMoveServer) {
                    HStack(spacing: Tokens.Spacing.s2) {
                        // Without a server, the same page adds one.
                        if info.realServer == nil {
                            SyncOptionLine(
                                title: "Add a server",
                                detail: "Also sync through your own inkstead-sync server, without losing notes"
                            )
                        } else {
                            SyncOptionLine(
                                title: "Move to another server",
                                detail: "Switch to another inkstead-sync server without losing notes"
                            )
                        }
                        Spacer(minLength: Tokens.Spacing.s2)
                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(colors.onSurfaceMuted)
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .disabled(isWorking)
                .accessibilityIdentifier("sync.moveServer")
            }
            InkTapArea(role: .destructive, inList: true, action: onTurnOff) {
                Text("Turn off sync on this device")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(colors.danger)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .disabled(isWorking)
            .accessibilityIdentifier("sync.turnOff")
        } header: {
            Text("Options")
        }
    }
}

/// A device in the Devices section: "This iPad" for this one, else the dot
/// and when it was last seen.
private struct SyncDeviceLine: View {
    let device: SyncDevice

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// The "This iPhone" badge: not in Lumen on a narrow page, where the line under the name already says it and
    /// the badge cut the name off.
    private var showsBadge: Bool { device.isThisDevice && !(LumenSync.isOn && sizeClass == .compact) }

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            DeviceRow(device: device, showsLastSeen: !device.isThisDevice)
            if showsBadge {
                Text(verbatim: device.platform == "ios" ? L10n.tr("This iPhone") : L10n.tr("This iPad"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    // Lumen: a soft badge (board `This iPad`).
                    .padding(.horizontal, LumenSync.isOn ? 8 : 0)
                    .padding(.vertical, LumenSync.isOn ? 3 : 0)
                    .background { if LumenSync.isOn { Capsule().fill(colors.tintSoft) } }
            }
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityHidden(true)
        }
        .frame(minHeight: Tokens.Size.hitTarget)
        .contentShape(Rectangle())
    }
}

/// An option that opens a page; the list row draws the chevron.
private struct SyncOptionLine: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(colors.onSurface)
            Text(detail)
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
        }
        .padding(.vertical, Tokens.Spacing.s1)
        .accessibilityElement(children: .combine)
    }
}

/// "Tell me when sync stops", with the permission asked when it is turned on.
private struct SyncStopToggle: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var isOn = SyncStopAlert.isEnabled

    var body: some View {
        InkToggle(isOn: Binding(get: { isOn }, set: { value in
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
                InkButton(variant: .quiet) {
                    store.syncNow()
                } label: {
                    Label("Sync now", systemImage: "arrow.clockwise")
                }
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
        .padding(.vertical, Tokens.Spacing.s2)
    }

    private var badge: some View {
        Label {
            Text(verbatim: info.health.title)
                .font(.caption.weight(.semibold))
        } icon: {
            Image(systemName: info.health.systemImage(transports: info.transports))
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
        TimelineView(.periodic(from: ShellClock.start, by: 30)) { context in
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
                        .fill(device.isThisDevice ? colors.accentContainer : colors.surfaceSunken) // selected-edge: marks this device in the diagram, not a choice; Devices below names it "This iPad"
                )
                .padding(.vertical, 4)
            Text(verbatim: device.platformName)
                .font(.caption2)
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(wrappingAtLargeSizes: 1)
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
    @Environment(LibraryStore.self) private var store

    var body: some View {
        List {
            LanSyncSection()
            CloudSyncSection()
            WebDavSyncSection()
        }
        .navigationTitle(Text("Change method"))
        .navigationBarTitleDisplayMode(.inline)
        // A failed Disconnect says why, over the Settings sheet.
        .storeErrorAlert(store)
    }
}

/// What Devices says about itself (provisional wording, waiting for Ali). Pure, for the tests.
enum SyncDeviceWords {
    /// "Only this iPad so far…" while this device is the only one; nil once another has joined.
    static func onlyThisDevice(_ devices: [SyncDevice]) -> String? {
        // Empty while the list loads: nothing to say yet.
        guard !devices.isEmpty, devices.allSatisfy(\.isThisDevice) else { return nil }
        let this = devices.first?.platform ?? SyncIdentity.platform
        return this == "ios"
            ? L10n.tr("Only this iPhone so far. Add a device to sync with your iPad or Mac.")
            : L10n.tr("Only this iPad so far. Add a device to sync with your iPhone or Mac.")
    }
}
