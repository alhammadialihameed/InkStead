// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Where the tool buttons are, so a tip can point at its tool.
struct TipAnchorKey: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]

    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Marks a control a tip can point at.
    func tipAnchor(_ id: String) -> some View {
        anchorPreference(key: TipAnchorKey.self, value: .bounds) { [id: $0] }
    }

    /// The tips layer of the editor (flow 11, Tips A1): the bubble above the
    /// tool it is about, or above the tools when that tool isn't on screen.
    func editorTips(lumen: NotebookEditorModel? = nil) -> some View {
        overlayPreferenceValue(TipAnchorKey.self) { anchors in
            TipLayer(anchors: anchors, lumen: lumen)
        }
    }
}

private struct TipLayer: View {
    let anchors: [String: Anchor<CGRect>]

    let lumen: NotebookEditorModel?
    @State private var tips = Tips.shared

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let width = min(360, size.width - 32)
            if let lumen, tips.current == .penSettings {
                if let anchor = anchors[InkTip.penSettings.anchorID], !lumen.showsMoreTools, !lumen.showsPenBox {
                    let top = proxy[anchor].minY
                    LumenWritingHint(model: lumen)
                        .padding(.horizontal, 16)
                        .frame(width: size.width, height: max(0, top - 48), alignment: .bottom)
                        .transition(.inkFade)
                }
            } else if let tip = tips.current, tip.isStatusLine {
                // The prototype's dark status line, centered above the tray.
                let tray = anchors[tip.anchorID].map { proxy[$0] }
                TipStatusLine(tip: tip)
                    .frame(maxWidth: min(560, size.width - 32))
                    .frame(width: size.width, height: max(0, (tray?.minY ?? size.height - 120) - 12), alignment: .bottom)
                    .transition(.inkFade)
            } else if let tip = tips.current {
                let target = anchors[tip.anchorID].map { proxy[$0] }
                let midX = target?.midX ?? size.width / 2
                let x = min(max(midX, width / 2 + 16), size.width - width / 2 - 16)
                let bottom = (target?.minY ?? size.height - 120) - 6
                TipBubble(tip: tip, arrowX: target == nil ? nil : midX - (x - width / 2))
                    .frame(width: width)
                    .frame(width: size.width, height: max(0, bottom), alignment: .bottom)
                    .offset(x: x - size.width / 2)
                    .transition(.inkPop(anchor: .bottom))
            } else if let message = tips.confirmation {
                // At the tool, above the editor's own toast (Undone · Redo).
                let target = tips.confirmationTip.flatMap { anchors[$0.anchorID] }.map { proxy[$0] }
                let half: CGFloat = 150
                let x = min(max(target?.midX ?? size.width / 2, half + 16), size.width - half - 16)
                Label(message, systemImage: "checkmark")
                    .font(.footnote.weight(.semibold))
                    .labelStyle(TipConfirmationStyle())
                    .frame(width: size.width, height: max(0, (target?.minY ?? size.height - 120) - 60), alignment: .bottom)
                    .offset(x: x - size.width / 2)
                    .transition(.inkFade)
                    .task(id: message) {
                        try? await Task.sleep(for: .seconds(3))
                        if tips.confirmation == message {
                            withInkExit(Tokens.Motion.toast) { tips.confirmation = nil }
                        }
                    }
                    .accessibilityIdentifier("tip.confirmation")
            }
        }
        .inkAnimation(Tokens.Motion.popover, value: tips.current)
        .onChange(of: tips.current) { _, tip in
            if let tip { UIAccessibility.post(notification: .announcement, argument: tip.title) }
        }
    }
}

/// "Write on the page. Tap the active pen again for its settings." (flow 2,
/// Writing A2): a dark pill with a dot above the tray that goes by itself
/// after a few seconds, or when the pen box opens or the pen writes.
private struct TipStatusLine: View {
    let tip: InkTip

    @Environment(\.inkColors) private var colors
    @State private var tips = Tips.shared

    var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Circle()
                .fill(colors.surface)
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text(verbatim: tip.title)
                .font(.footnote.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(colors.surface)
        .padding(.horizontal, 14)
        .padding(.vertical, Tokens.Spacing.s2)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(colors.onSurface))
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("tip.\(tip.rawValue)")
        .task {
            try? await Task.sleep(for: .seconds(4.2))
            withInkExit(Tokens.Motion.toast) { tips.dismiss(tip) }
        }
    }
}

private struct TipConfirmationStyle: LabelStyle {
    @Environment(\.inkColors) private var colors

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Tokens.Spacing.s2) {
            configuration.icon.foregroundStyle(colors.accentContainer)
            configuration.title
        }
        .foregroundStyle(colors.surface)
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s2)
        .background(Capsule().fill(colors.onSurface))
        .accessibilityElement(children: .combine)
    }
}

/// The dark bubble: icon, title, line, Got it and Turn off tips, with an
/// arrow down to the tool.
struct TipBubble: View {
    let tip: InkTip
    /// Where the arrow sits, from the bubble's leading edge; nil for none.
    let arrowX: CGFloat?

    @Environment(\.inkColors) private var colors
    @State private var tips = Tips.shared

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                Image(systemName: tip.systemImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(colors.accentContainer)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                        .strokeBorder(colors.onSurfaceMuted, lineWidth: 1))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: tip.title)
                        .font(.subheadline.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(verbatim: tip.line)
                        .font(.footnote)
                        .opacity(0.8)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                InkTapArea {
                    tips.dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .opacity(0.7)
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("Close"))
            }
            HStack {
                InkTapArea {
                    tips.dismiss()
                } label: {
                    Text("Got it")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .padding(.horizontal, Tokens.Spacing.s4)
                        .frame(minHeight: 36)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).fill(colors.surface))
                }
                .accessibilityIdentifier("tip.gotIt")
                Spacer()
                InkTapArea {
                    tips.turnOff()
                    Tips.shared.confirmation = L10n.tr("Tips are off. Turn them on again in Settings › General.")
                } label: {
                    Text("Turn off tips")
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 36)
                }
                .accessibilityIdentifier("tip.turnOff")
            }
        }
        .foregroundStyle(colors.surface)
        .padding(Tokens.Spacing.s4)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .fill(colors.onSurface)
                .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
        )
        .overlay(alignment: .bottomLeading) {
            if let arrowX {
                Triangle()
                    .fill(colors.onSurface)
                    .frame(width: 18, height: 9)
                    .offset(x: max(16, arrowX - 9), y: 9)
                    .accessibilityHidden(true)
            }
        }
        .padding(.bottom, arrowX == nil ? 0 : 9)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tip.\(tip.rawValue)")
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            p.closeSubpath()
        }
    }
}

/// "Write anywhere on the page. It saves as you go." on the empty first
/// notebook (flow 11, First open); gone after the first stroke.
struct FirstOpenHint: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        Label {
            Text("Write anywhere on the page. It saves as you go.")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurface)
        } icon: {
            Image(systemName: "pencil")
                .foregroundStyle(colors.accent)
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s2)
        .background(Capsule().fill(colors.surfaceRaised).shadow(color: .black.opacity(0.08), radius: 6, y: 2))
        .overlay(Capsule().strokeBorder(colors.outlineStrong))
        .allowsHitTesting(false)
        .accessibilityIdentifier("editor.firstHint")
    }
}
