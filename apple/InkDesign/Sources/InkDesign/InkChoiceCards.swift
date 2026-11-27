// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Choice card (design/elements/choice-card.json, group 1 Controls). Apple step: none, our own card. iOS has no radio
// button, so each card is a Button with the selected trait and a filled check circle at the trailing end; the group is
// announced "1 of 3". All parts from the element tokens in all six themes. VoiceOver: "On this device, Recommended. Your
// notes stay here. You can sync later. Selected, button, 1 of 3." HIG: Buttons, Accessibility.

/// One of the choices: a title, a line that says what it means, and optionally a badge (Recommended), a reason it can't
/// be chosen yet (a pill), and a small picture (the theme's page, a hand).
public struct InkChoice<Value: Hashable>: Identifiable {
    public let value: Value
    let title: Text
    let line: Text?
    let badge: Text?
    let notYet: Text?
    let preview: AnyView?

    public var id: Value { value }

    public init(_ value: Value, _ title: Text, line: Text? = nil, badge: Text? = nil, notYet: Text? = nil, preview: AnyView? = nil) {
        self.value = value
        self.title = title
        self.line = line
        self.badge = badge
        self.notYet = notYet
        self.preview = preview
    }
}

/// Two to four large choices; exactly one is chosen.
public struct InkChoiceCards<Value: Hashable>: View {
    public enum Arrangement: Sendable { case stacked, sideBySide }

    @Binding private var selection: Value
    private let choices: [InkChoice<Value>]
    private let arrangement: Arrangement

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    public init(selection: Binding<Value>, choices: [InkChoice<Value>], arrangement: Arrangement = .stacked) {
        _selection = selection
        self.choices = choices
        self.arrangement = arrangement
    }

    private var motion: InkElementMotion {
        InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
    }

    public var body: some View {
        // Side-by-side cards stack from 1.5 times the default text size.
        let layout = arrangement == .sideBySide && dynamicTypeSize < .xxLarge
            ? AnyLayout(HStackLayout(alignment: .top, spacing: Tokens.Spacing.s3))
            : AnyLayout(VStackLayout(spacing: Tokens.Spacing.s3))
        layout {
            ForEach(Array(choices.enumerated()), id: \.element.id) { index, choice in
                Button {
                    withAnimation(motion.change(Tokens.Motion.select)) { selection = choice.value }
                } label: {
                    InkChoiceCardBody(choice: choice, chosen: choice.value == selection)
                }
                .buttonStyle(InkChoiceCardButton())
                .disabled(choice.notYet != nil)
                .focusEffectDisabled()
                .accessibilityAddTraits(choice.value == selection ? .isSelected : [])
                .accessibilityValue(Text("\(index + 1) of \(choices.count)"))
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
    }
}

/// The colors of a card in a state, each from its element token (`choice-card-…`). Chosen has two marks: the 2 pt accent
/// edge and the filled check circle; the fill alone never shows it.
struct InkChoiceLook: Equatable {
    let fill: Color
    let edge: Color
    let edgeWidth: CGFloat
    let mark: Color
    let title: Color
    let text: Color

    static func of(chosen: Bool, enabled: Bool, _ c: Tokens.Color) -> InkChoiceLook {
        guard enabled else {
            let disabled = ChoiceCardTokens.disabled(c)
            return InkChoiceLook(fill: ChoiceCardTokens.fill(c), edge: disabled, edgeWidth: 1, mark: disabled, title: disabled, text: disabled)
        }
        return chosen
            ? InkChoiceLook(
                fill: ChoiceCardTokens.selectedFill(c), edge: ChoiceCardTokens.selectedEdge(c), edgeWidth: 2,
                mark: ChoiceCardTokens.selectedMark(c), title: ChoiceCardTokens.selectedTitle(c), text: ChoiceCardTokens.selectedTitle(c)
            )
            : InkChoiceLook(
                fill: ChoiceCardTokens.fill(c), edge: ChoiceCardTokens.edge(c), edgeWidth: 1,
                mark: ChoiceCardTokens.mark(c), title: ChoiceCardTokens.title(c), text: ChoiceCardTokens.text(c)
            )
    }
}

enum InkChoiceMetrics {
    static let mark: CGFloat = 22
    static var radius: CGFloat { Tokens.Radius.l }
}

/// One card in one state. The group draws it live; the gallery and the tests draw each state.
struct InkChoiceCardBody<Value: Hashable>: View {
    let choice: InkChoice<Value>
    let chosen: Bool
    var pressed = false
    var focused = false
    var enabledOverride: Bool?

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @ScaledMetric(relativeTo: .headline) private var baselineBelowLineCenter: CGFloat = 6

    var body: some View {
        let enabled = enabledOverride ?? isEnabled
        let look = InkChoiceLook.of(chosen: chosen, enabled: enabled, colors)
        let shape = RoundedRectangle(cornerRadius: InkChoiceMetrics.radius, style: .continuous)
        let baselineBelowLineCenter = baselineBelowLineCenter
        return HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                if let preview = choice.preview {
                    preview.accessibilityHidden(true)
                }
                if let badge = choice.badge {
                    // The badge sits after the title when both fit on the line, and under it otherwise: squeezed into
                    // the title's line it was cut off (iPad audit batch 4: 'Recommended' in a narrow column below
                    // xxLarge, where the old size threshold still put it beside the title).
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
                            title(look).fixedSize()
                            badgeView(badge).fixedSize()
                        }
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                            title(look)
                            badgeView(badge).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } else {
                    title(look)
                }
                if let line = choice.line {
                    line.font(.subheadline).foregroundStyle(look.text)
                }
                if let notYet = choice.notYet {
                    notYet
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(ChoiceCardTokens.pillLabel(colors))
                        .padding(.horizontal, Tokens.Spacing.s2)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(ChoiceCardTokens.pillFill(colors)))
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            mark(look)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + baselineBelowLineCenter }
        }
        .padding(Tokens.Spacing.s4)
        .background(shape.fill(look.fill))
        .overlay(shape.strokeBorder(look.edge, lineWidth: look.edgeWidth))
        .contentShape(shape)
        .modifier(InkFocusRing(shape: shape, color: ChoiceCardTokens.focus(colors), isFocused: (focused || isFocused) && enabled))
        .scaleEffect(pressed ? 0.98 : 1)
        #if os(iOS)
        .contentShape(.hoverEffect, shape)
        .hoverEffect(.highlight)
        #endif
    }

    private func title(_ look: InkChoiceLook) -> some View {
        choice.title.font(.headline).foregroundStyle(look.title)
    }

    private func badgeView(_ badge: Text) -> some View {
        badge
            .font(.caption2.weight(.semibold))
            .foregroundStyle(ChoiceCardTokens.badgeLabel(colors))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Tokens.Spacing.s2)
            .padding(.vertical, 2)
            .background(Capsule().fill(ChoiceCardTokens.badgeFill(colors)))
    }

    /// The empty circle, or the filled check circle of the chosen card (at the trailing end, as on iOS).
    @ViewBuilder
    private func mark(_ look: InkChoiceLook) -> some View {
        ZStack {
            if chosen {
                Circle().fill(look.mark)
                Image(systemName: "checkmark")
                    .font(.caption2.weight(.bold))
                    // The circle keeps its size (InkChoiceMetrics.mark); the check stays inside it.
                    .dynamicTypeSize(...DynamicTypeSize.large)
                    .foregroundStyle(ChoiceCardTokens.markCheck(colors))
            } else {
                Circle().strokeBorder(look.mark, lineWidth: 1.5)
            }
        }
        .frame(width: InkChoiceMetrics.mark, height: InkChoiceMetrics.mark)
        .accessibilityHidden(true)
    }
}

private struct InkChoiceCardButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        InkChoiceCardPressed(label: configuration.label, pressed: configuration.isPressed)
    }
}

private struct InkChoiceCardPressed<Label: View>: View {
    let label: Label
    let pressed: Bool

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        label
            .scaleEffect(pressed && motion.moves ? 0.98 : 1)
            .animation(motion.movement(Tokens.Motion.crossfade), value: pressed)
    }
}
