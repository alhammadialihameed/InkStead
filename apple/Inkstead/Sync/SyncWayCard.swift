// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// One way to sync as a card with a radio, for the first run's "Choose how
/// to sync" (flow 7, Choose A4): icon, name, speed and price, and, for the
/// own cloud while it is chosen, the providers as chips with the folder
/// note. A way this build cannot offer is dimmed with its reason.
struct SyncWayCard: View {
    let way: SyncWay
    @Binding var choice: SyncChoice

    @Environment(\.inkColors) private var colors

    private var isSelected: Bool { choice.way == way }
    private var isAvailable: Bool { choice.isAvailable(way) }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkTapArea {
                withInkAnimation(Tokens.Motion.disclosure) { choice.pick(way) }
            } label: {
                HStack(spacing: Tokens.Spacing.s3) {
                    SyncWayIcon(way: way)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                        if way != .inkstead, let reason = choice.reason(way) {
                            Text(verbatim: reason)
                                .font(.caption)
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: Tokens.Spacing.s2)
                    // iOS marks the chosen one of a list with a check, not a radio button.
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(colors.accent)
                        .opacity(isSelected ? 1 : 0)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .disabled(!isAvailable)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityIdentifier("onboarding.way.\(way.rawValue)")

            if way == .cloud, isSelected {
                SyncCloudChips(choice: $choice)
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .fill(isSelected ? colors.accentContainer : colors.surfaceRaised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .strokeBorder(isSelected ? colors.accent : colors.outline, lineWidth: isSelected ? 1.5 : 1)
        )
        // A disabled button already dims its content; the card stays, so
        // the reason can still be read.
    }

    private var title: LocalizedStringKey {
        switch way {
        case .inkstead: "Inkstead Sync"
        case .cloud: "Your own cloud"
        case .server: "Your own server"
        case .lan: "Same Wi-Fi only"
        }
    }

    private var detail: LocalizedStringKey {
        switch way {
        case .inkstead: "Under a second · Not available yet"
        case .cloud: "A few seconds · Free"
        case .server: "Under a second · Free"
        case .lan: "Instant at home · Free"
        }
    }

}

/// The own cloud's providers as chips, with the folder note: under the own cloud while it is chosen, in the classic
/// and the Lumen first run. They go under each other when a row has no room.
struct SyncCloudChips: View {
    @Binding var choice: SyncChoice

    @State private var showsICloudHelp = false
    @Environment(\.inkColors) private var colors
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tokens.Spacing.s2) { chipList }
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) { chipList }
            }
            Text("Only Inkstead's own folder is used. It holds encrypted pieces, never readable notes.")
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .transition(.inkFade)
        .iCloudHelp(isPresented: $showsICloudHelp)
        // iCloud can be turned on or off in the Settings app meanwhile.
        .task(id: scenePhase) {
            if scenePhase == .active { choice.update(configured: SyncChoice.current.configured) }
        }
    }

    private var chipList: some View {
        ForEach(SyncChoice.cloudChips) { service in
            CloudChip(service: service, isSelected: choice.cloud == service, isAvailable: choice.isAvailable(service)) {
                if choice.isAvailable(service) {
                    withInkAnimation(Tokens.Motion.crossfade) { choice.pick(service) }
                } else {
                    showsICloudHelp = true
                }
            }
        }
    }
}

/// A provider of the own cloud, as a chip.
private struct CloudChip: View {
    let service: CloudService
    let isSelected: Bool
    let isAvailable: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTapArea(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Label {
                    // Unavailable: the disabled color and its reason, on a sunken chip; no fading.
                    Text(verbatim: service.name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isAvailable ? colors.onSurface : colors.onSurfaceDisabled)
                        .lineLimit(wrappingAtLargeSizes: 1)
                } icon: {
                    Image(systemName: service.transport.symbol)
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                if !isAvailable {
                    Text(verbatim: service.unavailableText)
                        .font(.caption2)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(minHeight: Tokens.Size.hitTarget, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(isAvailable ? colors.surfaceRaised : colors.surfaceSunken))
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .strokeBorder(isSelected ? colors.accent : colors.outline, lineWidth: isSelected ? 1.5 : 1)
            )
            .contentShape(Rectangle())
        }
        .disabled(!isAvailable && !service.isICloudOff)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("onboarding.cloud.\(service.rawValue)")
    }
}

/// The icon of a way in its rounded square: the mark for Inkstead Sync.
struct SyncWayIcon: View {
    let way: SyncWay
    /// The square's size at the default text size; it grows with the text.
    var size: CGFloat = 36

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        if LumenSync.isOn, way != .inkstead {
            // Lumen: the route's symbol in white on its colour (board `methodRow`).
            Image(systemName: way == .cloud ? SyncWay.ownCloudSymbol : (way == .server ? "server.rack" : "wifi"))
                .font(.body.weight(.medium))
                .foregroundStyle(LumenSyncArt.symbol)
                .frame(width: size * scale, height: size * scale)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(LumenSyncArt.route(way)))
                .accessibilityHidden(true)
        } else {
            classic
        }
    }

    private var classic: some View {
        Group {
            switch way {
            case .inkstead:
                BrandMark()
                    .frame(height: size * scale * 0.55)
            case .cloud:
                Image(systemName: SyncWay.ownCloudSymbol)
                    .foregroundStyle(colors.onAccentContainer)
            case .server:
                Image(systemName: "server.rack")
                    .foregroundStyle(colors.surfaceRaised)
            case .lan:
                Image(systemName: "wifi")
                    .foregroundStyle(colors.onSurface)
            }
        }
        .font(.body)
        .frame(width: size * scale, height: size * scale)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(background))
        .accessibilityHidden(true)
    }

    private var background: Color {
        switch way {
        case .inkstead, .cloud: colors.accentContainer
        case .server: colors.onSurface
        case .lan: colors.surfaceSunken
        }
    }
}
