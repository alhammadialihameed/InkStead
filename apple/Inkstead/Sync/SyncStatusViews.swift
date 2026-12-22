// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The sync status as the app shows it (SYN-12): the card at the foot of the
// iPad sidebar, its details popover, and the row on the iPhone's Notes tab.

extension SyncHealth {
    /// The state's symbol, the same in the sidebar card, the phone's row,
    /// the details and the settings page. The iCloud symbols are Apple's
    /// for iCloud only: they show only while iCloud is the one way this
    /// library syncs; every other way gets the neutral sync arrows.
    func systemImage(transports: [SyncTransport]) -> String {
        let iCloudOnly = transports == [.iCloud]
        switch self {
        case .off where LibraryStore.isInFolder: return "folder"
        case .off: return UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        case .upToDate: return iCloudOnly ? "checkmark.icloud" : "arrow.triangle.2.circlepath"
        case .sending: return iCloudOnly ? "arrow.triangle.2.circlepath.icloud" : "arrow.triangle.2.circlepath"
        case .connecting: return iCloudOnly ? "icloud" : "ellipsis.circle"
        case .offline: return iCloudOnly ? "icloud.slash" : "wifi.slash"
        case .noDeviceNearby: return "wifi"
        case .attention: return iCloudOnly ? "exclamationmark.icloud" : "exclamationmark.arrow.triangle.2.circlepath"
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
        case .noDeviceNearby: L10n.tr("Same Wi-Fi")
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
        case .noDeviceNearby: L10n.tr("No other device on this network right now")
        case .attention(let message): message ?? L10n.tr("Open sync settings to see what is wrong")
        }
    }

    func tint(_ colors: Tokens.Color) -> Color {
        switch self {
        case .off, .upToDate, .sending, .connecting, .noDeviceNearby: colors.onAccentContainer
        case .offline: colors.warning
        case .attention: colors.danger
        }
    }

    func background(_ colors: Tokens.Color) -> Color {
        switch self {
        case .off, .upToDate, .sending, .connecting, .noDeviceNearby: colors.accentContainer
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
    /// The ways this library syncs: they pick the symbol (iCloud's only for iCloud).
    var transports: [SyncTransport] = []
    /// The square's size at the default text size; it grows with the text.
    var size: CGFloat = 32

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .subheadline) private var scale: CGFloat = 1

    var body: some View {
        Image(systemName: health.systemImage(transports: transports))
            .font(.subheadline)
            .foregroundStyle(health.tint(colors))
            .frame(width: size * scale, height: size * scale)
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
    /// The window is compact (Split View, Slide Over): the popover shows as a sheet.
    @State private var windowIsCompact = false

    private var indexing: Bool {
        store.isIndexing && store.indexIsSlow && !store.indexState.ready
    }

    /// An import running, also with its sheet closed (flow 1).
    private var importing: ImportRun? {
        guard let run = store.importRun, !run.isFinished else { return nil }
        return run
    }

    var body: some View {
        let info = store.syncInfo
        VStack(spacing: Tokens.Spacing.s2) {
            if let run = importing {
                ImportProgressBanner(run: run, identifierPrefix: "sidebar.importing") {
                    store.reopenImportProgress()
                }
            }
            HStack(spacing: Tokens.Spacing.s2) {
                InkTapArea {
                    if info.isEnabled { showsDetails = true } else { onSyncSettings() }
                } label: {
                    HStack(spacing: Tokens.Spacing.s3) {
                        SyncHealthIcon(health: info.health, transports: info.transports)
                        VStack(alignment: .leading, spacing: 0) {
                            // The same word as the details and Sync settings (item C3).
                            // One line in every language: a long word shrinks a
                            // little, then truncates, but never breaks.
                            Text(verbatim: info.health.title)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(wrappingAtLargeSizes: 1)
                                .minimumScaleFactor(0.7)
                                .allowsTightening(true)
                            if let run = importing {
                                // Flow 1: "Importing, 62%" or "Waiting for your choice".
                                Text(verbatim: run.bannerLabel)
                                    .font(.caption)
                                    .foregroundStyle(run.needsDecision ? colors.warning : colors.onSurfaceMuted)
                                    .lineLimit(wrappingAtLargeSizes: 1)
                                    .contentTransition(.numericText())
                                    .accessibilityIdentifier("sidebar.importing")
                                ProgressView(value: Double(run.percent) / 100)
                                    .progressViewStyle(.linear)
                                    .tint(run.needsDecision ? colors.warning : colors.accent)
                                    .scaleEffect(y: 0.6)
                                    .padding(.top, 2)
                                    .accessibilityHidden(true)
                            } else if indexing {
                                // Flow 11, Library A3: indexing shows here, with no popover.
                                Text(verbatim: IndexingHint.label(store.indexState))
                                    .font(.caption)
                                    .foregroundStyle(colors.onSurfaceMuted)
                                    .lineLimit(wrappingAtLargeSizes: 1)
                                    .accessibilityIdentifier("sidebar.indexing")
                                ProgressView(value: store.indexState.fraction)
                                    .progressViewStyle(.linear)
                                    .tint(colors.accent)
                                    .scaleEffect(y: 0.6)
                                    .padding(.top, 2)
                                    .accessibilityHidden(true)
                            } else {
                                TimelineView(.periodic(from: ShellClock.start, by: 30)) { _ in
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
                .accessibilityElement(children: .combine)
                .accessibilityHint(Text("Shows sync details and your devices"))
                .accessibilityIdentifier("sidebar.sync")
                .popover(isPresented: $showsDetails, arrowEdge: .leading) {
                    SyncDetailsView(
                        onAddDevice: { showsDetails = false; onAddDevice() },
                        onSettings: { showsDetails = false; onSyncSettings() },
                        isSheet: windowIsCompact
                    )
                    .environment(store)
                    .inkThemed()
                    .frame(minWidth: 340, idealWidth: 360)
                    // In compact width (Split View, Slide Over) a sheet sized to
                    // the card, with Done (SyncDetailsView).
                    .presentationCompactAdaptation(.sheet)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                }

                InkTapArea(action: onSettings) {
                    Image(systemName: "gearshape")
                        .font(.body)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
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
            .background(WindowSizeClassReader(isCompact: $windowIsCompact).accessibilityHidden(true))
        }
    }
}

/// Active import banner shown while an import runs in the background or waits for a mid-way choice (flow 1).
struct ImportProgressBanner: View {
    let run: ImportRun
    var identifierPrefix = "import.banner"
    let onOpen: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: run.needsDecision ? "exclamationmark.circle.fill" : "square.and.arrow.down")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(run.needsDecision ? colors.warning : colors.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: run.bannerLabel)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(wrappingAtLargeSizes: 2)
                    ProgressView(value: Double(run.percent) / 100)
                        .progressViewStyle(.linear)
                        .tint(run.needsDecision ? colors.warning : colors.accent)
                        .scaleEffect(y: 0.7)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                InkButton(run.bannerActionTitle, variant: run.needsDecision ? .primary : .secondary, action: onOpen)
                    .controlSize(.small)
                    .fixedSize()
                    .accessibilityIdentifier("\(identifierPrefix).\(run.needsDecision ? "decide" : "showProgress")")
            }
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .padding(.vertical, Tokens.Spacing.s2)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .fill(run.needsDecision ? colors.warningContainer : colors.surfaceRaised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .strokeBorder(run.needsDecision ? colors.warning : colors.outline, lineWidth: 1)
        )
    }
}

/// Whether the window (not this view) has the compact width, where a
/// popover is shown as a sheet. Inside a popover SwiftUI reports compact
/// too, so the presenter asks the window.
private struct WindowSizeClassReader: UIViewRepresentable {
    @Binding var isCompact: Bool

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.onChange = { compact in isCompact = compact }
        return probe
    }

    func updateUIView(_ probe: Probe, context: Context) {
        probe.onChange = { compact in isCompact = compact }
    }

    final class Probe: UIView {
        var onChange: ((Bool) -> Void)?
        private var last: Bool?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { return nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            report()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            report()
        }

        private func report() {
            guard let window else { return }
            let compact = window.traitCollection.horizontalSizeClass == .compact
            guard compact != last else { return }
            last = compact
            DispatchQueue.main.async { [weak self] in self?.onChange?(compact) }
        }
    }
}

/// What the status card opens (flow 7, Status A1): the state with its icon
/// and line, the rows the app knows (Sync, Connection, Waiting to send; the
/// storage used is not known to this build), the devices with when they
/// were last seen, and Add device and Sync settings.
struct SyncDetailsView: View {
    let onAddDevice: () -> Void
    let onSettings: () -> Void
    /// Shown as a sheet (compact width) instead of a popover: gets a bar with Done.
    var isSheet = false

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss
    @State private var devices: [SyncDevice] = []

    var body: some View {
        if isSheet {
            // Shown as a sheet: a bar with Done, and the card scrolls.
            NavigationStack {
                ScrollView { card }
                    .background(colors.surfaceRaised)
                    .navigationTitle(Text("Sync"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            InkBarButton("Done") { dismiss() }
                                .accessibilityIdentifier("sync.details.done")
                        }
                    }
            }
        } else {
            card
        }
    }

    private var card: some View {
        let info = store.syncInfo
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            HStack(spacing: Tokens.Spacing.s3) {
                SyncHealthIcon(health: info.health, transports: info.transports, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: info.health.title)
                        .font(.headline)
                        .foregroundStyle(colors.onSurface)
                    TimelineView(.periodic(from: ShellClock.start, by: 30)) { context in
                        Text(verbatim: SyncFacts.summary(info, now: context.date))
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("sync.details.state")

            VStack(spacing: 0) {
                ForEach(Array(SyncFacts.rows(info).enumerated()), id: \.offset) { index, row in
                    if index > 0 { Divider() }
                    SyncFactRow(title: row.title, value: row.value)
                }
            }
            .accessibilityIdentifier("sync.details.rows")

            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                Text("Your devices")
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityAddTraits(.isHeader)
                ForEach(devices) { device in
                    DeviceRow(device: device)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tokens.Spacing.s2) { detailButtons }
                VStack(spacing: Tokens.Spacing.s2) { detailButtons }
            }
        }
        .padding(Tokens.Spacing.s4)
        .background(colors.surfaceRaised)
        .task(id: info) {
            // Also every 30 s: contact over the same Wi-Fi changes "last
            // seen" without a status event from the server (item 3).
            while !Task.isCancelled {
                guard let backend = store.backend else { return }
                let list = await Task.detached(priority: .utility) { (try? backend.devices()) ?? [] }.value
                devices = SyncDevice.ordered(list)
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }
}

extension SyncDetailsView {
    @ViewBuilder fileprivate var detailButtons: some View {
        if store.syncInfo.canAddDevice {
            InkButton(variant: .secondary, action: onAddDevice) {
                Label("Add device", systemImage: "plus")
                    .lineLimit(wrappingAtLargeSizes: 1)
                    .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("sync.details.addDevice")
        }
        InkButton(variant: .secondary, action: onSettings) {
            Label("Sync settings", systemImage: "gearshape")
                .lineLimit(wrappingAtLargeSizes: 1)
                .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("sync.details.settings")
    }
}

extension SyncDevice {
    /// This device first, then the others by when they were last seen.
    static func ordered(_ list: [SyncDevice]) -> [SyncDevice] {
        list.sorted { a, b in
            if a.isThisDevice != b.isThisDevice { return a.isThisDevice }
            return a.lastSeenMs > b.lastSeenMs
        }
    }

    /// Seen in the last five minutes: the dot beside "last seen" is green.
    func isRecent(now: Date = .now) -> Bool {
        if isThisDevice { return true }
        guard let lastSeen else { return false }
        return now.timeIntervalSince(lastSeen) < 5 * 60
    }
}

enum SyncFacts {
    struct Row: Equatable {
        var title: String
        var value: String
    }

    /// The popover's rows (Status A1), only those the app knows: how this
    /// library syncs, the connection and what waits to be sent. The storage
    /// used is not reported by the core, so its row is left out.
    static func rows(_ info: SyncInfo) -> [Row] {
        [
            Row(title: L10n.tr("Sync"), value: method(info)),
            Row(title: L10n.tr("Connection"), value: connection(info)),
            Row(title: L10n.tr("Waiting to send"), value: info.pending == 0 ? L10n.tr("Nothing") : L10n.tr("\(info.pending) changes")),
        ]
    }

    /// "Own cloud · Google Drive", "Own server" or "Same Wi-Fi only".
    static func method(_ info: SyncInfo) -> String {
        let clouds = info.clouds
        if !clouds.isEmpty {
            return L10n.tr("Own cloud · \(clouds.map(\.name).joined(separator: ", "))")
        }
        if info.server != nil || info.transports.contains(.server) { return L10n.tr("Own server") }
        if info.isDirect || info.transports.isEmpty { return L10n.tr("Same Wi-Fi only") }
        return info.transportSummary ?? L10n.tr("Off")
    }

    /// The status card's headline: "Your 4 devices are in step" while
    /// everything is sent, else what is going on.
    static func headline(_ info: SyncInfo) -> String {
        if case .upToDate = info.health, info.deviceCount > 1 {
            return L10n.tr("Your \(info.deviceCount) devices are in step")
        }
        return info.health.detail(deviceCount: info.deviceCount)
    }

    /// "Last change from Galaxy Tab, 2 min ago" (flow 7, Status A2): the
    /// other device whose change arrived last, by its name in the device
    /// list. Nil until a change arrived, and for a device this list does not
    /// know (a removed one).
    static func lastChange(_ info: SyncInfo, devices: [SyncDevice], now: Date = .now) -> String? {
        guard info.isEnabled, let id = info.lastChangeDevice, info.lastChangeMs > 0,
              let device = devices.first(where: { $0.id == id && !$0.isThisDevice }) else { return nil }
        let name = device.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let when = Date(timeIntervalSince1970: Double(info.lastChangeMs) / 1000)
        return CG.tr("Last change from \(name), \(SyncTime.relative(when, now: now).localizedLowercase)")
    }

    /// "Same Wi-Fi · end-to-end encrypted", or the server's host.
    static func encryptedLine(_ info: SyncInfo) -> String {
        let ways = info.clouds.isEmpty ? (info.serverHost ?? info.transportSummary) : info.transportSummary
        guard let ways else { return L10n.tr("End-to-end encrypted") }
        return L10n.tr("\(ways) · end-to-end encrypted")
    }

    /// The line under the state: "Everything sent and received, just now".
    static func summary(_ info: SyncInfo, now: Date = .now) -> String {
        if info.secretsUnavailable { return keysWaitForUnlock }
        if case .upToDate = info.health {
            return L10n.tr("Everything sent and received, \(SyncTime.relative(info.lastSynced, now: now).localizedLowercase)")
        }
        return info.health.detail(deviceCount: info.deviceCount)
    }

    /// ADR 0002: the Keychain cannot be read before the first unlock; sync starts when the app comes back.
    static var keysWaitForUnlock: String { L10n.tr("Sync keys aren't readable yet. Unlock this device.") }

    static func connection(_ info: SyncInfo) -> String {
        let host = info.serverHost ?? ""
        switch info.phase {
        case .off: return L10n.tr("Off")
        case .connecting: return L10n.tr("Connecting to \(host)")
        case .online: return ways(info) ?? L10n.tr("Server \(host)")
        case .offline: return info.secretsUnavailable ? keysWaitForUnlock : L10n.tr("No connection")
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
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the accessibility sizes the value goes under its name (UI-21 item 2).
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            Text(verbatim: title)
                .foregroundStyle(colors.onSurfaceMuted)
            if !typeSize.isAccessibilitySize { Spacer(minLength: Tokens.Spacing.s4) }
            Text(verbatim: value)
                .foregroundStyle(colors.onSurface)
                .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
        }
        .font(.subheadline)
        .padding(.vertical, Tokens.Spacing.s2)
        .accessibilityElement(children: .combine)
    }
}

/// One device: icon, name, platform and when it was last seen, with a dot
/// that is green while it was seen in the last five minutes (Status A1).
struct DeviceRow: View {
    let device: SyncDevice
    var showsLastSeen = true

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .subheadline) private var box: CGFloat = 30

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            if LumenSync.isOn {
                // Lumen: the device's symbol in white on its platform's tile (board `devRow`).
                Image(systemName: LumenSync.symbol(platform: device.platform))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(LumenSyncArt.symbol)
                    .frame(width: box * 1.2, height: box * 1.2)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(LumenSync.tile(platform: device.platform, colors: colors)))
                    .accessibilityHidden(true)
            } else {
                Image(systemName: device.systemImage)
                    .font(.subheadline)
                    .foregroundStyle(device.isThisDevice ? colors.onAccentContainer : colors.onSurfaceMuted)
                    .frame(width: box, height: box)
                    .background(
                        RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                            .fill(device.isThisDevice ? colors.accentContainer : colors.surfaceSunken) // selected-edge: marks this device, not a choice; "This iPad" says it
                    )
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: device.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(wrappingAtLargeSizes: 1)
                    // Lumen: the end of a device's name tells devices apart ("… iPhone 17"), so it stays.
                    .truncationMode(LumenSync.isOn ? .middle : .tail)
                Text(verbatim: device.detail)
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            Spacer(minLength: Tokens.Spacing.s2)
            if showsLastSeen {
            TimelineView(.periodic(from: ShellClock.start, by: 30)) { context in
                HStack(spacing: Tokens.Spacing.s1) {
                    Circle()
                        .fill(device.isRecent(now: context.date) ? colors.success : colors.outlineStrong)
                        .frame(width: 6, height: 6)
                        .accessibilityHidden(true)
                    Text(verbatim: device.isThisDevice ? L10n.tr("Now") : SyncTime.relative(device.lastSeen, now: context.date))
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension SyncDevice {
    /// "iPadOS · This iPad", "Android · Phone" or the platform alone.
    var detail: String {
        if isThisDevice {
            return platform == "ios" ? L10n.tr("\(platformName) · This iPhone") : L10n.tr("\(platformName) · This iPad")
        }
        return platform == "ios" ? L10n.tr("\(platformName) · Phone") : platformName
    }
}

/// The sync status as a list row, for the iPhone's Notes tab.
struct SyncStatusRow: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    var body: some View {
        let info = store.syncInfo
        HStack(spacing: Tokens.Spacing.s3) {
            SyncHealthIcon(health: info.health, transports: info.transports, size: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: info.health.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                Text(verbatim: info.health.detail(deviceCount: info.deviceCount))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(wrappingAtLargeSizes: 2)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("notes.sync")
    }
}

/// The start of the shell's 30-second timelines (relative times, sync status). `.periodic(from: .now, …)` made a new
/// schedule each time a view's body ran, so every redraw of the sidebar or a tile re-armed its timer; on the iPad the
/// split view redraws both columns often (train 5, iPad PDF samples). One fixed start keeps the schedule equal.
enum ShellClock {
    static let start = Date()
}
