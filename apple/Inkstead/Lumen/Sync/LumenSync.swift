// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The Lumen look of Settings › Sync and devices (board gen/places/sync.js), behind `LumenFlags.sync`. Presentation only:
// every action here is a closure the classic page passes in, or the same `store` call it makes (Sync now). Nothing in
// this file reaches the core, the keys or the Keychain (ADR 0002); `LumenSyncTests` keeps it that way.

/// The Lumen sync screens' own strings, in Lumen/Sync/LumenSync.xcstrings (en, nl, ar), in the in-app language.
enum LumenSyncStrings {
    static let table = "LumenSync"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

enum LumenSync {
    /// Whether Sync and devices draws its Lumen look (`LumenFlags.sync`, off by default).
    @MainActor static var isOn: Bool { LumenFlags.shared.sync }

    static func symbol(platform: String) -> String {
        switch platform.lowercased() {
        case "ios", "iphone": "iphone"
        case "ipados", "ipad": "ipad"
        case "android": "rectangle.portrait"
        case "harmonyos", "boox", "eink": "ipad.gen1"
        case "macos", "windows", "linux": "desktopcomputer"
        default: "display"
        }
    }

    /// The ways under "How your devices sync": the ones set up, also while none is connected, so a chosen way
    /// doesn't drop off the list after a restart with no other device nearby.
    static func routes(_ info: SyncInfo) -> [SyncTransport] {
        info.ways
    }

    /// A device's tile colour by its platform (board `devColor`): Apple devices in the accent fill, Android green,
    /// HarmonyOS and e-ink slate.
    static func tile(platform: String, colors: Tokens.Color) -> Color {
        switch platform {
        case "android": LumenSyncArt.android
        case "harmonyos", "boox", "eink": LumenSyncArt.slate
        default: colors.accentFill
        }
    }
}

/// The fixed colours of the Sync board that are not theme tokens: platform and route tiles, with a white symbol.
enum LumenSyncArt {
    // ink-content-begin: the Sync board's category tiles (platforms, routes), the same in every theme
    static let android = Color(hex: 0x46A758)
    static let slate = Color(hex: 0x5B6B8C)
    static let symbol = Color(hex: 0xFFFFFF)

    /// A route's tile (board `methodRow`): Same Wi-Fi teal, the own cloud blue, the own server slate.
    static func route(_ way: SyncWay) -> Color {
        switch way {
        case .lan: Color(hex: 0x12A594)
        case .cloud: Color(hex: 0x2F6FDB)
        case .server: Color(hex: 0x5B6B8C)
        case .inkstead: Color(hex: 0x8E4EC6)
        }
    }
    // ink-content-end
}

/// The status card in Lumen (board `okHero` and `stCard`). Up to date: the hero, with the state over the headline,
/// when it last synced with "end-to-end encrypted", Sync now and Add a device, and on a wide page the check in its
/// soft ring. Any other state: its symbol on a tinted tile, the state and what it means, and Sync now.
///
/// The state changes by itself while the page is open. The card is as tall as its tallest state then, so the rows under
/// it don't move under the person's finger (#1230).
struct LumenSyncStatusCard: View {
    let info: SyncInfo
    let devices: [SyncDevice]
    let onSyncNow: () -> Void
    let onAddDevice: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(info.statesByItself.enumerated()), id: \.offset) { _, state in
                LumenSyncStatusCardState(info: state, devices: devices, onSyncNow: {}, onAddDevice: {})
                    .hidden()
            }
            LumenSyncStatusCardState(info: info, devices: devices, onSyncNow: onSyncNow, onAddDevice: onAddDevice)
        }
    }

    static func overline(deviceCount: Int) -> String {
        let others = max(0, deviceCount - 1)
        let count = L10n.number(others)
        switch AppSettings.shared.languageCode {
        case "nl": return "Synchronisatie · " + count + (others == 1 ? " ander apparaat" : " andere apparaten")
        case "ar": return "المزامنة · أجهزة أخرى: " + count
        default: return "Sync · " + count + (others == 1 ? " other device" : " other devices")
        }
    }
}

/// The card in one state.
private struct LumenSyncStatusCardState: View {
    let info: SyncInfo
    let devices: [SyncDevice]
    let onSyncNow: () -> Void
    let onAddDevice: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass

    @Environment(\.dynamicTypeSize) private var typeSize
    private var wide: Bool { sizeClass == .regular && !typeSize.isAccessibilitySize }

    private var isHero: Bool { info.health == .upToDate }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 16))
        layout {
            if !isHero {
                Image(systemName: info.health.systemImage(transports: info.transports))
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(info.health.tint(colors))
                    .frame(width: 54, height: 54)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(info.health.background(colors)))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Label {
                    Text(verbatim: isHero ? LumenSyncStatusCard.overline(deviceCount: max(info.deviceCount, devices.count)) : info.health.title)
                } icon: {
                    Image(systemName: info.health.systemImage(transports: info.transports))
                }
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(isHero ? colors.onSurfaceMuted : info.health.tint(colors))
                .accessibilityIdentifier("sync.status.badge")
                Text(verbatim: headline)
                    .font(wide ? .title2.bold() : .title3.bold())
                    .tracking(-0.5)
                    .foregroundStyle(colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("sync.status.headline")
                TimelineView(.periodic(from: ShellClock.start, by: 30)) { context in
                    Text(verbatim: lastLine(now: context.date))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // List can propose an icon-only width to a Label during the
                // horizontal fit check. Keep both words and symbol together.
                Group {
                    if wide && isHero {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: Tokens.Spacing.s2) { buttons }.fixedSize(horizontal: true, vertical: false)
                            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) { buttons }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) { buttons }
                    }
                }
                .padding(.top, Tokens.Spacing.s3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isHero, wide {
                Image(systemName: "checkmark")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(LumenSyncArt.symbol)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(colors.success))
                    .background(Circle().fill(colors.successContainer).padding(-8))
                    .background(Circle().stroke(colors.successContainer, lineWidth: 2).padding(-16))
                    .background(Circle().stroke(colors.successContainer, lineWidth: 1).padding(-25))
                    .accessibilityIdentifier("sync.status.check")
                    .padding(.horizontal, 26)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, wide ? 20 : 14)
        .padding(.horizontal, wide ? 8 : 2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sync.status")
    }

    private var headline: String {
        // A transport error may contain a private path. Keep the status card path-free.
        if case .attention = info.health { return LumenSyncStrings.tr("Check the connection in Diagnostics.") }
        return isHero ? info.health.title : SyncFacts.headline(info)
    }

    @ViewBuilder
    private var buttons: some View {
        InkButton(variant: isHero ? .primary : .secondary, action: onSyncNow) {
            actionLabel("Sync now", symbol: "arrow.clockwise")
        }
        .disabled(info.phase == .offline && !info.isDirect)
        .accessibilityIdentifier("sync.syncNow")
        if isHero && info.canAddDevice {
            InkButton(variant: .secondary, action: onAddDevice) {
                actionLabel("Add a device", symbol: "plus")
            }
            .accessibilityIdentifier("sync.status.addDevice")
        }
    }

    @ViewBuilder
    private func actionLabel(_ title: LocalizedStringKey, symbol: String) -> some View {
        if typeSize.isAccessibilitySize {
            Text(title)
                .padding(.vertical, Tokens.Spacing.s2)
        } else {
            Label(title, systemImage: symbol)
                .labelStyle(.titleAndIcon)
        }
    }

    /// "Last sync 2 min ago · end-to-end encrypted", or the last change from another device (Status A2).
    private func lastLine(now: Date) -> String {
        let last = SyncFacts.lastChange(info, devices: devices, now: now)
            ?? L10n.tr("Last sync: \(SyncTime.relative(info.lastSynced, now: now))")
        return last + " · " + SyncFacts.encryptedLine(info)
    }
}

/// Sync off in Lumen (board `offCard`): the cloud with a line through it on a soft tile, "Sync is off" and what it
/// means. The ways to sync and to join follow under it, as on the classic page.
struct LumenSyncOffCard: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(alignment: .center, spacing: Tokens.Spacing.s4) {
            Image(systemName: "icloud.slash")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(colors.onSurfaceMuted)
                .frame(width: 54, height: 54)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(colors.surfaceSunken))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Sync is off")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("sync.off")
                Text("Your notes are saved as files on this device. Turn on sync to have them on your other tablets and phones too, within a second of writing.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, Tokens.Spacing.s3)
    }
}

/// "Add a device" as a row of the device list in Lumen: the plus on an accent tile, the words in the accent.
struct LumenAddDeviceLabel: View {
    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .subheadline) private var box: CGFloat = 36

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: "plus")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onAccentFill)
                .frame(width: box, height: box)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(colors.accentFill))
                .accessibilityHidden(true)
            Text("Add a device")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.accent)
        }
        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// This device's sync keys are gone (ADR 0002, `SyncInfo.secretsMissing`) in Lumen (board `keyCard`): the key on a
/// warning tile, what happened and what stays, over the classic page's own way back: Restore with a recovery code
/// (`RecoverLibraryView`) when `withCode` (a server), else Turn off sync. Only the state the app already knows;
/// nothing here reads, makes or replaces a key.
struct LumenSyncKeyMissingCard: View {
    var withCode = true
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.s4) {
            Image(systemName: "key.slash")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(colors.warning)
                .frame(width: 54, height: 54)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(colors.warningContainer))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Label {
                    Text(verbatim: LumenSyncStrings.tr("Key missing"))
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(colors.warning)
                Text("This device's sync keys are missing")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Group {
                    if withCode {
                        Text("Your notes are here as files. To sync this library again, restore it with your recovery code.")
                    } else {
                        Text("Your notes are here as files. This library syncs without a server, so a recovery code cannot bring it back. Turn off sync here, then add this device again from one of your other devices.")
                    }
                }
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Tokens.Spacing.s3)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("sync.keysMissing")
    }
}

/// The Lumen sync pages' lists on the grouped canvas (`surface-grouped`, the system's grouped grey in light) with
/// raised rows, in every theme: light no longer shows white rows on a white page.
struct LumenSyncCanvas: ViewModifier {
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        if LumenSync.isOn {
            content
                .scrollContentBackground(.hidden)
                .background(colors.surfaceGrouped.ignoresSafeArea())
        } else {
            content
        }
    }
}

/// A row of a Lumen sync list: the raised surface, as a card on the grouped canvas.
struct LumenSyncRow: ViewModifier {
    var healthy = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.inkEInk) private var eink
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate

    static func showsGradient(healthy: Bool, increasedContrast: Bool, differentiate: Bool, eink: Bool) -> Bool {
        healthy && LumenGlow.isShown(increasedContrast: increasedContrast, differentiateWithoutColor: differentiate, eink: eink)
    }

    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        if LumenSync.isOn {
            content.listRowBackground(colors.surfaceRaised.overlay {
                if !reduceTransparency, Self.showsGradient(healthy: healthy,
                                      increasedContrast: contrast == .increased || DisplaySettings.shared.increaseContrast,
                                      differentiate: differentiate, eink: eink) {
                    LumenGlow(leadingLight: true)
                        .scaleEffect(x: -1, y: 1)
                        .accessibilityHidden(true)
                }
            })
        } else {
            content
        }
    }
}

extension View {
    /// The Lumen sync list's grouped canvas (no change with the flag off).
    func lumenSyncCanvas() -> some View { modifier(LumenSyncCanvas()) }

    /// The Lumen sync list row's raised surface (no change with the flag off).
    func lumenSyncRow() -> some View { modifier(LumenSyncRow()) }
}

/// Words of Add a device that name the other device. The classic words say "tablet"; in Lumen an iPhone says
/// "device", since the other one may be a phone, a tablet or a Mac.
@MainActor
enum LumenSyncWords {
    /// "device" in Lumen on an iPhone; the classic "tablet" otherwise.
    static func usesDevice(lumen: Bool, idiom: UIUserInterfaceIdiom) -> Bool {
        lumen && idiom == .phone
    }

    private static func usesDevice() -> Bool {
        usesDevice(lumen: LumenSync.isOn, idiom: UIDevice.current.userInterfaceIdiom)
    }

    static var scanTitle: Text {
        usesDevice() ? Text(verbatim: LumenSyncStrings.tr("Scan this code with your other device"))
            : Text("Scan this code with your other tablet")
    }

    /// Step 1 of Add a device. The translated words stand for themselves: they are no key of the main table, so
    /// `Text` shows them as they are.
    static var openOnNewStep: LocalizedStringKey {
        usesDevice() ? LocalizedStringKey(LumenSyncStrings.tr("Open Inkstead on the new device"))
            : "Open Inkstead on the new tablet"
    }

    /// A line of Join a library or Add a device that names a device: `device`, from the Lumen sync table, on an
    /// iPhone; the classic `tablet` words otherwise. An iPhone never says "Set up this tablet".
    static func deviceWords(
        _ tablet: LocalizedStringKey, device: String.LocalizationValue, usesDevice: Bool? = nil
    ) -> LocalizedStringKey {
        (usesDevice ?? Self.usesDevice()) ? LocalizedStringKey(LumenSyncStrings.tr(device)) : tablet
    }

    static var confirmQuestion: Text {
        usesDevice() ? Text(verbatim: LumenSyncStrings.tr("Does the other device show this code?"))
            : Text("Does the other tablet show this code?")
    }

    /// The countdown's second line in Lumen, on a line of its own: in Arabic the " · " joined line broke with the dot
    /// at the start of the second line.
    static func waiting(words: Bool) -> String {
        words ? LumenSyncStrings.tr("Waiting for the words…") : LumenSyncStrings.tr("Waiting for a scan…")
    }
}
