// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Checkbox (design/elements/checkbox.json, group 1 Controls). Apple step: own style. iOS has no checkbox
// (CheckboxToggleStyle is macOS only), so the style draws the box edge, fill and check from the element tokens in all six
// themes. On iPad and iPhone a choice in a settings list is a checkmark row (InkChoiceRow), and a single on/off setting
// is a Switch (#236). HIG: Toggles, Lists and tables (checkmarks for chosen rows), Accessibility.

/// The box of a task: tapping it marks the task done or not done. The text and the date of a task are separate
/// targets, so only the box toggles. `label` is what VoiceOver reads ("Hand in the lab report").
public struct InkCheckbox: View {
    @Binding private var isOn: Bool
    private let label: Text

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    public init(isOn: Binding<Bool>, label: Text) {
        _isOn = isOn
        self.label = label
    }

    private var motion: InkElementMotion {
        InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
    }

    public var body: some View {
        Button {
            withAnimation(motion.change(Tokens.Motion.crossfade)) { isOn.toggle() }
        } label: {
            EmptyView()
        }
        .buttonStyle(InkCheckboxButton(on: isOn, motion: motion))
        .focusEffectDisabled()
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? [.isToggle, .isSelected] : .isToggle)
    }
}

/// A `Toggle` drawn as a checkbox with its label beside it, for a task row: `Toggle(isOn: $done) { Text(title) }
/// .toggleStyle(.inkCheckbox)`. Done strikes the label through in the muted color.
public struct InkCheckboxStyle: ToggleStyle {
    var strikesThroughWhenDone: Bool

    public init(strikesThroughWhenDone: Bool = true) {
        self.strikesThroughWhenDone = strikesThroughWhenDone
    }

    public func makeBody(configuration: Configuration) -> some View {
        InkCheckboxRow(configuration: configuration, strikesThrough: strikesThroughWhenDone)
    }
}

public extension ToggleStyle where Self == InkCheckboxStyle {
    /// The design system's Checkbox for tasks.
    static var inkCheckbox: InkCheckboxStyle { InkCheckboxStyle() }
}

/// The colors of one state, each from its element token (`checkbox-…`).
struct InkCheckboxLook: Equatable {
    let edge: Color?
    let box: Color?
    let check: Color?
    let label: Color

    static func of(on: Bool, enabled: Bool, _ c: Tokens.Color) -> InkCheckboxLook {
        switch (enabled, on) {
        case (true, false):
            InkCheckboxLook(edge: CheckboxTokens.edge(c), box: nil, check: nil, label: CheckboxTokens.label(c))
        case (true, true):
            InkCheckboxLook(edge: nil, box: CheckboxTokens.boxOn(c), check: CheckboxTokens.check(c), label: CheckboxTokens.labelDone(c))
        case (false, false):
            InkCheckboxLook(edge: CheckboxTokens.edgeDisabled(c), box: nil, check: nil, label: CheckboxTokens.labelDisabled(c))
        case (false, true):
            InkCheckboxLook(
                edge: nil, box: CheckboxTokens.boxDisabledOn(c), check: CheckboxTokens.checkDisabled(c),
                label: CheckboxTokens.labelDisabled(c)
            )
        }
    }
}

enum InkCheckboxMetrics {
    static let box: CGFloat = 22
    static let edgeWidth: CGFloat = 2
    static var radius: CGFloat { Tokens.Radius.s }
    static let pressedScale: CGFloat = 0.94
}

/// The box in one state. The style draws it live; the gallery and the tests draw each state.
struct InkCheckboxBox: View {
    let on: Bool
    var enabled = true
    var pressed = false
    var focused = false
    var motion = InkElementMotion(reduced: false, eink: false)

    @Environment(\.inkColors) private var colors

    var body: some View {
        let look = InkCheckboxLook.of(on: on, enabled: enabled, colors)
        let metrics = InkCheckboxMetrics.self
        let shape = RoundedRectangle(cornerRadius: metrics.radius, style: .continuous)
        ZStack {
            if let box = look.box {
                shape.fill(box)
            }
            if let edge = look.edge {
                shape.strokeBorder(edge, lineWidth: metrics.edgeWidth)
            }
            if let check = look.check {
                InkCheckShape()
                    .stroke(check, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .padding(5)
                    // The check pops in from 0.6 with spring-snappy.
                    .transition(motion.moves ? .scale(scale: 0.6).combined(with: .opacity) : .opacity)
            }
        }
        .animation(motion.change(Tokens.Motion.select), value: on)
        .frame(width: metrics.box, height: metrics.box)
        .modifier(InkFocusRing(shape: shape, color: CheckboxTokens.focus(colors), isFocused: focused))
        .scaleEffect(pressed && motion.moves ? metrics.pressedScale : 1)
        .animation(motion.movement(Tokens.Motion.crossfade), value: pressed)
    }
}

/// The check mark, not mirrored in right to left.
struct InkCheckShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.08, y: rect.minY + rect.height * 0.55))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.38, y: rect.minY + rect.height * 0.82))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.92, y: rect.minY + rect.height * 0.2))
        return path
    }
}

private struct InkCheckboxButton: ButtonStyle {
    let on: Bool
    let motion: InkElementMotion

    func makeBody(configuration: Configuration) -> some View {
        InkCheckboxButtonBody(on: on, pressed: configuration.isPressed, motion: motion)
    }
}

private struct InkCheckboxButtonBody: View {
    let on: Bool
    let pressed: Bool
    let motion: InkElementMotion

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        InkCheckboxBox(on: on, enabled: isEnabled, pressed: pressed, focused: isFocused, motion: motion)
            // The check is not mirrored in right to left.
            .environment(\.layoutDirection, .leftToRight)
            .frame(width: motion.hitTarget, height: motion.hitTarget)
            .contentShape(Rectangle())
    }
}

/// A task row: the box at the leading end, on the first line of the label.
struct InkCheckboxRow: View {
    let configuration: ToggleStyleConfiguration
    let strikesThrough: Bool

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .body) private var baselineBelowLineCenter: CGFloat = 5.5

    var body: some View {
        let look = InkCheckboxLook.of(on: configuration.isOn, enabled: isEnabled, colors)
        let baselineBelowLineCenter = baselineBelowLineCenter
        return HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
            InkCheckbox(isOn: configuration.$isOn, label: Text(verbatim: ""))
                .accessibilityHidden(true)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + baselineBelowLineCenter }
            configuration.label
                .foregroundStyle(look.label)
                .strikethrough(strikesThrough && configuration.isOn, color: look.label)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(configuration.isOn ? [.isToggle, .isSelected] : .isToggle)
        .accessibilityAction { configuration.isOn.toggle() }
    }
}

/// A chosen row in a settings list on iPad and iPhone: the title, and a checkmark in `checkbox-mark` at the trailing
/// end when chosen. VoiceOver: "Show page numbers, selected, button".
public struct InkChoiceRow<Label: View>: View {
    private let isSelected: Bool
    private let action: () -> Void
    private let label: Label

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.inkEInk) private var eink

    public init(isSelected: Bool, action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.isSelected = isSelected
        self.action = action
        self.label = label()
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s3) {
                label
                    .foregroundStyle(isEnabled ? CheckboxTokens.label(colors) : CheckboxTokens.labelDisabled(colors))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isEnabled ? CheckboxTokens.mark(colors) : CheckboxTokens.labelDisabled(colors))
                    .opacity(isSelected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
