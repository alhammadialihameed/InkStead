// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The sync status as the app shows it (SYN-12): the card at the foot of the
// iPad sidebar, its details popover, and the row on the iPhone's Notes tab.

extension SyncHealth {
    var systemImage: String {
        switch self {
        case .off where LibraryStore.isInFolder: "folder"
        case .off: UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        case .upToDate: "checkmark.icloud"
        case .sending: "arrow.triangle.2.circlepath.icloud"
        case .connecting: "icloud"
        case .offline: "icloud.slash"
        case .attention: "exclamationmark.icloud"
        }
    }

    var title: String {
        switch self {
        case .off where LibraryStore.isInFolder: LibraryPlace.folder?.name ?? L10n.tr("In a synced folder")
        case .off: UIDevice.current.userInterfaceIdiom == .pad ? L10n.tr("On this iPad") : L10n.tr("On this iPhone")
        case .upToDate: L10n.tr("Up to date")
        case .sending: L10n.tr("Syncing")
        case .connecting: L10n.tr("Connecting…")
        case .offline: L10n.tr("Offline")
        case .attention: L10n.tr("Needs attention")
        }
    }

    /// The second line: what is going on, in a few words.
    func detail(deviceCount: Int) -> String {
        switch self {
        case .off where LibraryStore.isInFolder: L10n.tr("In a synced folder")
        case .off: L10n.tr("Saved as files")
        case .upToDate: deviceCount > 1 ? L10n.tr("Everything sent and received · \(deviceCount) devices") : L10n.tr("Everything sent and received")
        case .sending(let count): L10n.tr("Sending \(count) changes")
        case .connecting: L10n.tr("Reaching your server")
        case .offline(let count): count > 0 ? L10n.tr("\(count) changes waiting") : L10n.tr("Changes sync when you are back online")
        case .attention(let message): message ?? L10n.tr("Open sync settings to see what is wrong")
        }
    }

    func tint(_ colors: Tokens.Color) -> Color {
        switch self {
        case .off, .upToDate, .sending, .connecting: colors.onAccentContainer
        case .offline: colors.warning
        case .attention: colors.danger
        }
    }

    func background(_ colors: Tokens.Color) -> Color {
        switch self {
        case .off, .upToDate, .sending, .connecting: colors.accentContainer
        case .offline: colors.warningContainer
        case .attention: colors.dangerContainer
        }
    }
}

/// "just now", "2 min ago": relative to now, in the app's language.
enum SyncTime {
    static func relative(_ date: Date?, now: Date = .now) -> String {
        guard let date else { return L10n.tr("Never") }
        if abs(now.timeIntervalSince(date)) < 45 { return L10n.tr("Just now") }
        return date.formatted(.relative(presentation: .named, unitsStyle: .abbreviated).locale(AppSettings.shared.locale))
    }
}

/// The icon in its tinted square, as the sidebar card and the settings header show it.
struct SyncHealthIcon: View {
    let health: SyncHealth
    var size: CGFloat = 32

    @Environment(\.inkColors) private var colors

    var body: some View {
        Image(systemName: health.systemImage)
            .font(.subheadline)
            .foregroundStyle(health.tint(colors))
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                    .fill(health.background(colors))
            )
            .contentTransition(.symbolEffect(.replace))
            // The arrows turn while data is moving, and only then (design/motion.md, Sync status).
            .symbolEffect(.rotate, isActive: isMoving && !InkMotion.isOff && !InkMotion.isReduced)
            .accessibilityHidden(true)
    }

    private var isMoving: Bool {
        if case .sending = health { return true }
        return false
    }
}

/// Sync status and the settings gear, at the foot of the iPad sidebar.
/// Tapping the status shows the details and devices (flow 7).
struct SidebarSyncCard: View {
    let onSettings: () -> Void
    let onSyncSettings: () -> Void
    /// Opens Add a device directly, from the details' button.
    var onAddDevice: () -> Void = {}

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var showsDetails = false

    private var indexing: Bool {
        store.isIndexing && store.indexIsSlow && !store.indexState.ready
    }

    var body: some View {
        let info = store.syncInfo
        HStack(spacing: Tokens.Spacing.s2) {
            Button {
                if info.isEnabled { showsDetails = true } else { onSyncSettings() }
            } label: {
                HStack(spacing: Tokens.Spacing.s3) {
                    SyncHealthIcon(health: info.health)
                    VStack(alignment: .leading, spacing: 0) {
                        // The same word as the details and Sync settings (item C3).
                        // One line in every language: a long word shrinks a
                        // little, then truncates, but never breaks.
                        Text(verbatim: info.health.title)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .allowsTightening(true)
                        if indexing {
                            // Flow 11, Library A3: indexing shows here, with no popover.
                            Text(verbatim: IndexingHint.label(store.indexState))
                                .font(.caption)
                                .foregroundStyle(colors.onSurfaceMuted)
                                .lineLimit(1)
                                .accessibilityIdentifier("sidebar.indexing")
                            ProgressView(value: store.indexState.fraction)
                                .progressViewStyle(.linear)
                                .tint(colors.accent)
                                .scaleEffect(y: 0.6)
                                .padding(.top, 2)
                                .accessibilityHidden(true)
                        } else {
                            TimelineView(.periodic(from: .now, by: 30)) { _ in
                                Text(verbatim: info.health.detail(deviceCount: info.deviceCount))
                                    .font(.caption)
                                    .foregroundStyle(colors.onSurfaceMuted)
                                    .lineLimit(wrappingAtLargeSizes: 1)
                            }
                        }
                    }
                    // Takes the room the icons leave, without a spacer's extra gap.
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(1)
                    if info.isEnabled {
                        // The icons keep their size; the text gives way first.
                        TransportBadges(transports: info.transports)
                            .fixedSize()
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint(Text("Shows sync details and your devices"))
            .accessibilityIdentifier("sidebar.sync")
            .popover(isPresented: $showsDetails, arrowEdge: .leading) {
                SyncDetailsView(
                    onAddDevice: { showsDetails = false; onAddDevice() },
                    onSettings: { showsDetails = false; onSyncSettings() }
                )
                .environment(store)
                .inkThemed()
                .frame(minWidth: 340, idealWidth: 360)
                .presentationCompactAdaptation(.sheet)
            }

            Button(action: onSettings) {
                Image(systemName: "gearshape")
                    .font(.body)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(",", modifiers: .command)
            .accessibilityLabel(Text("Settings"))
            .accessibilityIdentifier("settings.open")
        }
        .padding(.leading, Tokens.Spacing.s2)
        .padding(.vertical, Tokens.Spacing.s1)
        .padding(.trailing, Tokens.Spacing.s1)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .fill(colors.surfaceRaised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .strokeBorder(colors.outline, lineWidth: 1)
        )
        .inkAnimation(Tokens.Motion.syncStatus, value: info.health)
    }
}

/// What the status card opens: the state in a few rows and the devices (SYN-12 step 2).
struct SyncDetailsView: View {
    let onAddDevice: () -> Void
    let onSettings: () -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var devices: [SyncDevice] = []

    var body: some View {
        let info = store.syncInfo
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            HStack(spacing: Tokens.Spacing.s3) {
                SyncHealthIcon(health: info.health, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: info.health.title)
                        .font(.headline)
                        .foregroundStyle(colors.onSurface)
                    Text(verbatim: info.health.detail(deviceCount: info.deviceCount))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }

            VStack(spacing: 0) {
                SyncFactRow(title: L10n.tr("Last sync"), value: SyncTime.relative(info.lastSynced))
                Divider()
                SyncFactRow(title: L10n.tr("Connection"), value: SyncFacts.connection(info))
                Divider()
                if LanPreference.isEnabled {
                    SyncFactRow(title: L10n.tr("Same Wi-Fi"), value: SyncFacts.nearby(info))
                    Divider()
                }
                SyncFactRow(title: L10n.tr("Waiting to send"), value: info.pending == 0 ? L10n.tr("Nothing") : L10n.tr("\(info.pending) changes"))
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))

            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                Text("Your devices")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityAddTraits(.isHeader)
                ForEach(devices) { device in
                    DeviceRow(device: device)
                }
            }

            HStack {
                Button(action: onAddDevice) {
                    Label("Add device", systemImage: "plus")
                }
                .buttonStyle(.bordered)
                Spacer()
                Button("Sync settings", action: onSettings)
                    .buttonStyle(.borderless)
            }
        }
        .padding(Tokens.Spacing.s4)
        .background(colors.surface)
        .task(id: info) {
            // Also every 30 s: contact over the same Wi-Fi changes "last
            // seen" without a status event from the server (item 3).
            while !Task.isCancelled {
                guard let backend = store.backend else { return }
                devices = await Task.detached(priority: .utility) { (try? backend.devices()) ?? [] }.value
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }
}

enum SyncFacts {
    static func connection(_ info: SyncInfo) -> String {
        let host = info.serverHost ?? ""
        switch info.phase {
        case .off: return L10n.tr("Off")
        case .connecting: return L10n.tr("Connecting to \(host)")
        case .online: return ways(info) ?? L10n.tr("Server \(host)")
        case .offline: return L10n.tr("No connection")
        case .error: return info.message ?? L10n.tr("Error")
        }
    }

    /// "Server sync.example.nl · Same Wi-Fi": the active ways, nil when the core names none.
    static func ways(_ info: SyncInfo) -> String? {
        let active = SyncTransport.allCases.filter { info.transports.contains($0) }
        guard !active.isEmpty else { return nil }
        return active.map { transport in
            if transport == .server, let host = info.serverHost { return L10n.tr("Server \(host)") }
            return transport.label
        }.joined(separator: " · ")
    }

    /// "2 devices nearby" on the same Wi-Fi.
    static func nearby(_ info: SyncInfo) -> String {
        info.lanPeers == 0 ? L10n.tr("None") : L10n.tr("\(info.lanPeers) devices nearby")
    }
}

struct SyncFactRow: View {
    let title: String
    let value: String

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(verbatim: title)
                .foregroundStyle(colors.onSurfaceMuted)
            Spacer(minLength: Tokens.Spacing.s4)
            Text(verbatim: value)
                .foregroundStyle(colors.onSurface)
                .multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
        .padding(.vertical, Tokens.Spacing.s2)
        .accessibilityElement(children: .combine)
    }
}

/// One device: icon, name, platform and when it was last seen.
struct DeviceRow: View {
    let device: SyncDevice

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: device.systemImage)
                .font(.body)
                .foregroundStyle(colors.onSurfaceMuted)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: device.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(wrappingAtLargeSizes: 1)
                Text(verbatim: device.isThisDevice
                     ? L10n.tr("\(device.platformName) · This device")
                     : device.platformName)
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            Spacer(minLength: Tokens.Spacing.s2)
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Text(verbatim: device.isThisDevice ? L10n.tr("Now") : SyncTime.relative(device.lastSeen, now: context.date))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The sync status as a list row, for the iPhone's Notes tab.
struct SyncStatusRow: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    var body: some View {
        let info = store.syncInfo
        HStack(spacing: Tokens.Spacing.s3) {
            SyncHealthIcon(health: info.health, size: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: info.health.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                Text(verbatim: info.health.detail(deviceCount: info.deviceCount))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(2)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("notes.sync")
    }
}
