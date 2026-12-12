// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Button (design/elements/button.json, group 1 Controls). Apple step: own style, a SwiftUI Button with
// InkButtonStyle, one ButtonStyle with the six variants. Pressed and disabled are drawn by the style from the element
// tokens, because the system's pressed and disabled looks can't be colored; no opacity on any token (#237). Kept from
// Button: tap, the button trait, keyboard activation, the pointer hover on iPad. VoiceOver: "Import PDF, button";
// disabled "Import PDF, dimmed, button". HIG: Buttons (a capsule for the main action, at least 44 × 44 pt).

/// The design system's Button. Pick the variant by what the action is: primary for the one main action of a screen or
/// sheet, secondary for the others, quiet for Cancel and actions in bars, quiet danger for a destructive action among quiet ones, danger for actions that
/// delete, icon for a
/// known action without a label.
public struct InkButtonStyle: ButtonStyle {
    public enum Variant: String, CaseIterable, Sendable {
        case primary, secondary, quiet, quietDanger, danger, icon
    }

    public var variant: Variant

    public init(_ variant: Variant) {
        self.variant = variant
    }

    public func makeBody(configuration: Configuration) -> some View {
        InkButtonBody(label: configuration.label, variant: variant, pressed: configuration.isPressed)
    }
}

public extension ButtonStyle where Self == InkButtonStyle {
    /// The one main action of a screen or sheet (Import PDF, Save). At most one per view.
    static var inkPrimary: InkButtonStyle { InkButtonStyle(.primary) }
    /// The other actions next to a primary one (Choose folder).
    static var inkSecondary: InkButtonStyle { InkButtonStyle(.secondary) }
    /// Cancel, Done, the text buttons in sheet headers and actions in bars.
    static var inkQuiet: InkButtonStyle { InkButtonStyle(.quiet) }
    /// A destructive action among quiet ones (Remove, Delete this recording, Sign out of the server): the label in
    /// danger with no fill. Use it on `Button(role: .destructive)`; a Dialog asks first where it can't be undone.
    static var inkQuietDanger: InkButtonStyle { InkButtonStyle(.quietDanger) }
    /// Delete forever, Erase, Sign out; always after a Dialog that asks first.
    static var inkDanger: InkButtonStyle { InkButtonStyle(.danger) }
    /// A known action without a label (More, Close). Give it a `Label`: the screen reader reads its title.
    static var inkIcon: InkButtonStyle { InkButtonStyle(.icon) }
}

/// The colors of one variant in one state, each from its element token (`button-…`).
struct InkButtonLook: Equatable {
    let fill: Color?
    let edge: Color?
    let label: Color

    static func of(_ variant: InkButtonStyle.Variant, enabled: Bool, _ c: Tokens.Color) -> InkButtonLook {
        let filled = variant == .primary || variant == .secondary || variant == .danger
        guard enabled else {
            return filled
                ? InkButtonLook(fill: ButtonTokens.disabledFill(c), edge: ButtonTokens.disabledEdge(c), label: ButtonTokens.disabledLabel(c))
                : InkButtonLook(fill: nil, edge: nil, label: ButtonTokens.disabledLabel(c))
        }
        return switch variant {
        case .primary: InkButtonLook(fill: ButtonTokens.primaryFill(c), edge: nil, label: ButtonTokens.primaryLabel(c))
        case .secondary:
            InkButtonLook(fill: ButtonTokens.secondaryFill(c), edge: ButtonTokens.secondaryEdge(c), label: ButtonTokens.secondaryLabel(c))
        case .quiet: InkButtonLook(fill: nil, edge: nil, label: ButtonTokens.quietLabel(c))
        case .quietDanger: InkButtonLook(fill: nil, edge: nil, label: ButtonTokens.quietDangerLabel(c))
        case .danger: InkButtonLook(fill: ButtonTokens.dangerFill(c), edge: nil, label: ButtonTokens.dangerLabel(c))
        case .icon: InkButtonLook(fill: nil, edge: nil, label: ButtonTokens.icon(c))
        }
    }
}

/// One button in one state. The style draws it live; the gallery and the tests draw each state.
struct InkButtonBody<Label: View>: View {
    let label: Label
    let variant: InkButtonStyle.Variant
    var pressed = false
    /// Set by the gallery and the tests; live buttons read the environment.
    var enabledOverride: Bool?
    var focusedOverride: Bool?

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @Environment(\.inkColors) private var colors
    @Environment(\.inkSoftControlEdges) private var softEdges
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    static var pressedScale: CGFloat { 0.97 }
    static var edgeWidth: CGFloat { 1 }

    var body: some View {
        let enabled = enabledOverride ?? isEnabled
        let focused = (focusedOverride ?? isFocused) && enabled
        let look = InkButtonLook.of(variant, enabled: enabled, colors)
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        let shape = Capsule()
        Group {
            // The icon only; the screen reader still reads the label's title.
            if variant == .icon { label.labelStyle(.iconOnly) } else { label }
        }
            .font(.callout.weight(.semibold))
            // The label grows with the text size and never truncates.
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(look.label)
            .padding(.horizontal, variant == .icon ? 0 : Tokens.Spacing.s4)
            .frame(minWidth: motion.hitTarget, minHeight: motion.hitTarget)
            .background {
                if let fill = look.fill { shape.fill(fill) }
            }
            .overlay {
                if let edge = look.edge, !softEdges || variant != .secondary { shape.strokeBorder(edge, lineWidth: Self.edgeWidth) }
            }
            // Without movement the press shows as a state layer in the label's color.
            .overlay {
                if pressed && !motion.moves { shape.fill(look.label.opacity(0.12)).accessibilityHidden(true) }
            }
            .contentShape(shape)
            #if os(iOS)
            .contentShape(.hoverEffect, shape)
            .hoverEffect(.highlight)
            #endif
            .modifier(InkFocusRing(shape: shape, color: ButtonTokens.focus(colors), isFocused: focused))
            .scaleEffect(pressed && motion.moves ? Self.pressedScale : 1)
            .animation(motion.movement(Tokens.Motion.crossfade), value: pressed)
            .focusEffectDisabled()
    }
}

/// A row of buttons: the primary action at the trailing end (the left in Arabic), the others before it. At the
/// largest text sizes the buttons stack, primary on top.
public struct InkButtonRow<Primary: View, Others: View>: View {
    private let primary: Primary
    private let others: Others

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(@ViewBuilder primary: () -> Primary, @ViewBuilder others: () -> Others) {
        self.primary = primary()
        self.others = others()
    }

    public var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: Tokens.Spacing.s2) {
                primary
                others
            }
        } else {
            HStack(spacing: Tokens.Spacing.s2) {
                others
                primary
            }
        }
    }
}
