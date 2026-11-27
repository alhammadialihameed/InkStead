// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Date quick picks (design/elements/date-quick-picks.json, group 1 Controls). Apple step: own style. The picks are
// Buttons drawn as chips in a radio group ("Tomorrow, selected, button, 2 of 5"), the rows under them (Remind me,
// Repeat, Priority) are buttons the screen fills with its Menu or NavigationLink. Everything from the element tokens;
// the popover is the system's on iPad and a sheet on iPhone. HIG: Popovers, Buttons.

/// The quick dates of a task: Today, Tomorrow, Next week, Pick a date…, No date. Exactly one is chosen (or none, when a
/// day was picked in the Calendar).
public struct InkDateQuickPicks<Value: Hashable>: View {
    @Binding private var selection: Value?
    private let picks: [InkSegment<Value>]

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    public init(selection: Binding<Value?>, picks: [InkSegment<Value>]) {
        _selection = selection
        self.picks = picks
    }

    public var body: some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        // Picks flow onto as many lines as they need; at large sizes one per line.
        InkFlowLayout(spacing: Tokens.Spacing.s2) {
            ForEach(Array(picks.enumerated()), id: \.element.id) { index, pick in
                let chosen = selection == pick.value
                Button {
                    withAnimation(motion.change(Tokens.Motion.select)) { selection = pick.value }
                } label: {
                    pick.title
                }
                .buttonStyle(InkQuickPickButton(chosen: chosen))
                .focusEffectDisabled()
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityValue(Text("\(index + 1) of \(picks.count)"))
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
    }
}

/// A row under the picks: an icon, the label, what is set, and a chevron. When the row can't be used, `disabledReason`
/// says why under it ("Notifications are off for Inkstead").
public struct InkQuickPickRow: View {
    private let systemImage: String
    private let label: Text
    private let value: Text?
    private let disabledReason: Text?
    private let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.inkEInk) private var eink

    public init(systemImage: String, label: Text, value: Text?, disabledReason: Text? = nil, action: @escaping () -> Void) {
        self.systemImage = systemImage
        self.label = label
        self.value = value
        self.disabledReason = disabledReason
        self.action = action
    }

    public var body: some View {
        let enabled = isEnabled && disabledReason == nil
        let dim = DateQuickPicksTokens.disabled(colors)
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: systemImage)
                    .foregroundStyle(enabled ? DateQuickPicksTokens.rowIcon(colors) : dim)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    label.foregroundStyle(enabled ? DateQuickPicksTokens.rowLabel(colors) : dim)
                    if let disabledReason {
                        disabledReason.font(.footnote).foregroundStyle(DateQuickPicksTokens.rowValue(colors))
                    }
                }
                Spacer(minLength: Tokens.Spacing.s2)
                if let value {
                    value.foregroundStyle(enabled ? DateQuickPicksTokens.rowValue(colors) : dim)
                }
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(enabled ? DateQuickPicksTokens.rowIcon(colors) : dim)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .overlay(alignment: .bottom) {
            Rectangle().fill(DateQuickPicksTokens.divider(colors)).frame(height: 1).accessibilityHidden(true)
        }
    }
}

/// The colors of a pick, each from its element token (`date-quick-picks-…`); chosen has the check and the 1.5 pt edge.
struct InkQuickPickLook: Equatable {
    let fill: Color
    let edge: Color
    let edgeWidth: CGFloat
    let label: Color
    let check: Color?

    static func of(chosen: Bool, enabled: Bool, _ c: Tokens.Color) -> InkQuickPickLook {
        guard enabled else {
            let dim = DateQuickPicksTokens.disabled(c)
            return InkQuickPickLook(fill: DateQuickPicksTokens.chipFill(c), edge: dim, edgeWidth: chosen ? 1.5 : 1, label: dim, check: chosen ? dim : nil)
        }
        return chosen
            ? InkQuickPickLook(
                fill: DateQuickPicksTokens.chosenFill(c), edge: DateQuickPicksTokens.chosenEdge(c), edgeWidth: 1.5,
                label: DateQuickPicksTokens.chosenLabel(c), check: DateQuickPicksTokens.chosenLabel(c)
            )
            : InkQuickPickLook(
                fill: DateQuickPicksTokens.chipFill(c), edge: DateQuickPicksTokens.chipEdge(c), edgeWidth: 1,
                label: DateQuickPicksTokens.chipLabel(c), check: nil
            )
    }
}

/// One pick in one state.
struct InkQuickPickBody<Label: View>: View {
    let label: Label
    let chosen: Bool
    var pressed = false
    var enabledOverride: Bool?

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let enabled = enabledOverride ?? isEnabled
        let look = InkQuickPickLook.of(chosen: chosen, enabled: enabled, colors)
        let shape = Capsule()
        HStack(spacing: Tokens.Spacing.s1) {
            if let check = look.check {
                Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(check).accessibilityHidden(true)
            }
            label.font(.subheadline).foregroundStyle(look.label)
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(minHeight: InkChipMetrics.height)
        .background(shape.fill(look.fill))
        .overlay(shape.strokeBorder(look.edge, lineWidth: look.edgeWidth))
        .modifier(InkFocusRing(shape: shape, color: DateQuickPicksTokens.focus(colors), isFocused: isFocused && enabled))
        .frame(minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget)
        .contentShape(Rectangle())
        .scaleEffect(pressed ? 0.97 : 1)
    }
}

private struct InkQuickPickButton: ButtonStyle {
    let chosen: Bool

    func makeBody(configuration: Configuration) -> some View {
        InkQuickPickBody(label: configuration.label, chosen: chosen, pressed: configuration.isPressed)
    }
}

/// Lays its children out in lines, left to right (right to left in Arabic), wrapping when a line is full.
struct InkFlowLayout: Layout {
    var spacing: CGFloat
    /// Takes the width of its widest row, not all the width it is offered (the edit bar).
    var hugs = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = lines(width: proposal.width ?? .infinity, subviews)
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: hugs ? width : proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(width: bounds.width, subviews) {
            var x = bounds.minX
            for index in line.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (line.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += line.height + spacing
        }
    }

    private struct Line {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func lines(width: CGFloat, _ subviews: Subviews) -> [Line] {
        var lines: [Line] = [Line()]
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            let needed = lines[lines.count - 1].indices.isEmpty ? size.width : lines[lines.count - 1].width + spacing + size.width
            if needed > width, !lines[lines.count - 1].indices.isEmpty {
                lines.append(Line())
            }
            var line = lines[lines.count - 1]
            line.width = line.indices.isEmpty ? size.width : line.width + spacing + size.width
            line.height = max(line.height, size.height)
            line.indices.append(index)
            lines[lines.count - 1] = line
        }
        return lines.filter { !$0.indices.isEmpty }
    }
}
