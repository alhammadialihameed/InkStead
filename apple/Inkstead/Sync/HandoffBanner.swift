// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// "Continue where you left off" (SYN-11): a bar at the top of the library
/// when another device was busy more recently than this one.
struct HandoffBanner: View {
    let handoff: HandoffInfo
    let onContinue: () -> Void
    let onDismiss: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: "arrow.turn.down.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onAccentContainer)
                .frame(width: 32, height: 32)
                .background(Circle().fill(colors.accentContainer))
                .accessibilityHidden(true)
            InkTapArea(action: onContinue) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Continue where you left off.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(wrappingAtLargeSizes: 1)
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text(verbatim: HandoffBanner.detail(handoff, now: context.date))
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .lineLimit(wrappingAtLargeSizes: 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("handoff.continue")
            InkButton("Open", variant: .quiet, action: onContinue)
                .fixedSize()
                .accessibilityIdentifier("handoff.open")
            InkTapArea(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("Dismiss"))
        }
        .padding(.leading, Tokens.Spacing.s3)
        .padding(.vertical, Tokens.Spacing.s1)
        .frame(maxWidth: 520)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .strokeBorder(colors.outline, lineWidth: 1)
        )
        .padding(.horizontal, Tokens.Spacing.s4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("handoff.banner")
    }
}

extension HandoffBanner {
    /// "Physics lab, on Sam's iPad, 2 min ago" (flow 7, handoff).
    static func detail(_ handoff: HandoffInfo, now: Date = .now) -> String {
        L10n.tr("\(LibraryPath.stem(handoff.path)), on \(handoff.deviceName), \(SyncTime.relative(handoff.at, now: now).localizedLowercase)")
    }
}

private struct HandoffBannerHost: View {
    let store: LibraryStore

    var body: some View {
        if let handoff = store.handoff, store.presented == nil {
            HandoffBanner(
                handoff: handoff,
                onContinue: { store.continueHandoff() },
                onDismiss: { store.dismissHandoff() }
            )
            .padding(.top, Tokens.Spacing.s2)
            .transition(.inkSlide(.top))
        }
    }
}

extension View {
    /// Shows the "Continue where you left off" bar over the top of the library.
    func handoffBanner(_ store: LibraryStore) -> some View {
        overlay(alignment: .top) {
            HandoffBannerHost(store: store)
                .inkAnimation(Tokens.Motion.bar, value: store.handoff)
                .clearOfFold()
        }
    }
}
