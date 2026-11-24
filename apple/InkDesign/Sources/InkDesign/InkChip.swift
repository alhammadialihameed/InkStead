// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Tag chip (design/elements/tag-chip.json, group 1 Controls). Apple step: own style. iOS has no chip control, so
// InkChipStyle (a ToggleStyle) draws the fill, edge, check and label from the element tokens in all six themes; a tag
// that only opens is a Button with the same look (InkTagButtonStyle). Clear (×) is a separate button with its own label.
// VoiceOver: "homework, button, selected"; "Remove chemistry, button". HIG: Buttons, Toggles.

/// A filter that turns on and off at once: `Toggle("Homework", isOn: $on).toggleStyle(.inkChip)`.
public struct InkChipStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        InkChipToggle(configuration: configuration)
    }
}

public extension ToggleStyle where Self == InkChipStyle {
    /// The design system's Tag chip as a filter.
    static var inkChip: InkChipStyle { InkChipStyle() }
}

/// A tag that opens what it names: `Button("chemistry") { … }.buttonStyle(.inkTag)`.
public struct InkTagButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        InkChipBody(label: configuration.label, selected: false, pressed: configuration.isPressed)
    }
}

public extension ButtonStyle where Self == InkTagButtonStyle {
    /// The design system's Tag chip as a tag that opens.
    static var inkTag: InkTagButtonStyle { InkTagButtonStyle() }
}

/// A chip that can be removed: the tag or filter, then its own × button ("Remove chemistry").
public struct InkRemovableChip: View {
    private let title: Text
    private let removeLabel: Text
    private let onRemove: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.inkEInk) private var eink

    /// - Parameter removeLabel: what VoiceOver says for ×, naming the chip ("Remove chemistry").
    public init(_ title: Text, removeLabel: Text, onRemove: @escaping () -> Void) {
        self.title = title
        self.removeLabel = removeLabel
        self.onRemove = onRemove
    }

    public var body: some View {
        let look = InkChipLook.of(selected: false, enabled: isEnabled, colors)
        HStack(spacing: 0) {
            title
                .padding(.leading, Tokens.Spacing.s3)
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isEnabled ? TagChipTokens.clear(colors) : TagChipTokens.disabledLabel(colors))
                    .frame(width: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget, height: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(removeLabel)
            .padding(.vertical, -(Tokens.Size.hitTarget - InkChipMetrics.height) / 2)
        }
        .font(.subheadline)
        .foregroundStyle(look.label)
        .frame(height: InkChipMetrics.height)
        .background(Capsule().fill(look.fill))
        .overlay(Capsule().strokeBorder(look.edge, lineWidth: look.edgeWidth))
        .frame(minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget)
    }
}

/// The small "New" label next to a heading or a row. Not a control.
public struct InkNewLabel: View {
    private let text: Text

    @Environment(\.inkColors) private var colors

    public init(_ text: Text) {
        self.text = text
    }

    public var body: some View {
        text
            .font(.caption2.weight(.semibold))
            .foregroundStyle(TagChipTokens.newLabel(colors))
            .padding(.horizontal, Tokens.Spacing.s2)
            .padding(.vertical, 2)
            .background(Capsule().fill(TagChipTokens.newFill(colors)))
    }
}

/// The colors of a chip in a state, each from its element token (`tag-chip-…`). Selected has two marks: the check and
/// the 1.5 pt accent edge; the fill alone never shows selection.
struct InkChipLook: Equatable {
    let fill: Color
    let edge: Color
    let edgeWidth: CGFloat
    let label: Color
    let check: Color?

    static func of(selected: Bool, enabled: Bool, _ c: Tokens.Color) -> InkChipLook {
        switch (enabled, selected) {
        case (true, false):
            InkChipLook(fill: TagChipTokens.fill(c), edge: TagChipTokens.edge(c), edgeWidth: 1, label: TagChipTokens.label(c), check: nil)
        case (true, true):
            InkChipLook(
                fill: TagChipTokens.selectedFill(c), edge: TagChipTokens.selectedEdge(c), edgeWidth: 1.5,
                label: TagChipTokens.selectedLabel(c), check: TagChipTokens.check(c)
            )
        case (false, false):
            InkChipLook(
                fill: TagChipTokens.disabledFill(c), edge: TagChipTokens.disabledEdge(c), edgeWidth: 1,
                label: TagChipTokens.disabledLabel(c), check: nil
            )
        case (false, true):
            InkChipLook(
                fill: TagChipTokens.disabledFill(c), edge: TagChipTokens.disabledEdge(c), edgeWidth: 1.5,
                label: TagChipTokens.disabledLabel(c), check: TagChipTokens.disabledLabel(c)
            )
        }
    }
}

enum InkChipMetrics {
    /// Drawn 32 pt high; the touch target stays 44 pt.
    static let height: CGFloat = 32
}

/// One chip in one state. The styles draw it live; the gallery and the tests draw each state.
struct InkChipBody<Label: View>: View {
    let label: Label
    let selected: Bool
    var pressed = false
    var enabledOverride: Bool?
    var focusedOverride: Bool?

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let enabled = enabledOverride ?? isEnabled
        let look = InkChipLook.of(selected: selected, enabled: enabled, colors)
        let motion = InkElementMotion(reduced: systemReduceMotion || appReduceMotion, eink: eink)
        let shape = Capsule()
        HStack(spacing: Tokens.Spacing.s1) {
            if let check = look.check {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(check)
                    .transition(motion.moves ? .scale(scale: 0.6).combined(with: .opacity) : .opacity)
                    .accessibilityHidden(true)
            }
            label
                .font(.subheadline)
                .foregroundStyle(look.label)
                // A short tag is never cut; a long one wraps the row of chips, not the chip.
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(minHeight: InkChipMetrics.height)
        .background(shape.fill(look.fill))
        .overlay(shape.strokeBorder(look.edge, lineWidth: look.edgeWidth))
        .modifier(InkFocusRing(shape: shape, color: TagChipTokens.focus(colors), isFocused: (focusedOverride ?? isFocused) && enabled))
        .animation(motion.change(Tokens.Motion.select), value: selected)
        .frame(minHeight: motion.hitTarget)
        .contentShape(Rectangle())
        .scaleEffect(pressed && motion.moves ? 0.97 : 1)
        .animation(motion.movement(Tokens.Motion.crossfade), value: pressed)
        #if os(iOS)
        .contentShape(.hoverEffect, shape)
        .hoverEffect(.highlight)
        #endif
    }
}

private struct InkChipToggle: View {
    let configuration: ToggleStyleConfiguration

    var body: some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            configuration.label
        }
        .buttonStyle(InkChipToggleButton(selected: configuration.isOn))
        .focusEffectDisabled()
        .sensoryFeedback(.selection, trigger: configuration.isOn)
        // "homework, button, selected"; an unselected filter says nothing about selection. Without this the
        // Toggle around it reads as a switch with a value.
        .accessibilityRepresentation {
            Button {
                configuration.isOn.toggle()
            } label: {
                configuration.label
            }
            .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
        }
    }
}

private struct InkChipToggleButton: ButtonStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        InkChipBody(label: configuration.label, selected: selected, pressed: configuration.isPressed)
    }
}
