// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 2 Containers, the first five: Card, Section header, Popover, Sheet and Side panel (design/elements/*.json).
// Each is the system's own container where the page says so (popover, sheet, inspector) with our content and
// backgrounds from the element tokens, or our own style where the system can't take our colors (card, header).

// MARK: Card

/// The design system's Card: `GroupBox { … } label: { … }.groupBoxStyle(.inkCard)`. A solid `card-fill` with the
/// `card-edge` hairline (Liquid Glass stays for bars, not cards); VoiceOver reads the card as one group.
/// HIG: Layout (grouping related content).
public struct InkCardStyle: GroupBoxStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        InkCardBody(label: configuration.label, content: configuration.content)
    }
}

public extension GroupBoxStyle where Self == InkCardStyle {
    /// The design system's Card.
    static var inkCard: InkCardStyle { InkCardStyle() }
}

/// A quick action card (the empty library's ways in): the whole card is one button with the `card-action-edge`.
public struct InkCardButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        InkCardButtonBody(label: configuration.label, pressed: configuration.isPressed)
    }
}

public extension ButtonStyle where Self == InkCardButtonStyle {
    /// A Card that is one button (Import PDF, New notebook).
    static var inkCardButton: InkCardButtonStyle { InkCardButtonStyle() }
}

/// A fact on an info card: the label, and the value after it or under it when it doesn't fit.
public struct InkInfoRow: View {
    private let label: Text
    private let value: Text

    @Environment(\.inkColors) private var colors

    public init(_ label: Text, value: Text) {
        self.label = label
        self.value = value
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                label.foregroundStyle(CardTokens.text(colors))
                Spacer(minLength: Tokens.Spacing.s3)
                value.foregroundStyle(CardTokens.title(colors)).multilineTextAlignment(.trailing)
            }
            VStack(alignment: .leading, spacing: 2) {
                label.foregroundStyle(CardTokens.text(colors))
                value.foregroundStyle(CardTokens.title(colors))
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

enum InkCardMetrics {
    static var radius: CGFloat { Tokens.Radius.l }
}

struct InkCardBody<Label: View, Content: View>: View {
    let label: Label
    let content: Content

    @Environment(\.inkColors) private var colors

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: InkCardMetrics.radius, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            label.font(.headline).foregroundStyle(CardTokens.title(colors))
            content.font(.subheadline).foregroundStyle(CardTokens.text(colors))
        }
        .padding(Tokens.Spacing.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(CardTokens.fill(colors)))
        .overlay(shape.strokeBorder(CardTokens.edge(colors), lineWidth: 1))
        .accessibilityElement(children: .contain)
    }
}

private struct InkCardButtonBody<Label: View>: View {
    let label: Label
    let pressed: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        let shape = RoundedRectangle(cornerRadius: InkCardMetrics.radius, style: .continuous)
        label
            .foregroundStyle(isEnabled ? CardTokens.title(colors) : CardTokens.disabled(colors))
            .padding(Tokens.Spacing.s4)
            .frame(maxWidth: .infinity, minHeight: motion.hitTarget, alignment: .leading)
            .background(shape.fill(CardTokens.fill(colors)))
            .overlay(shape.strokeBorder(isEnabled ? CardTokens.actionEdge(colors) : CardTokens.disabled(colors), lineWidth: 1))
            .contentShape(shape)
            .modifier(InkFocusRing(shape: shape, color: CardTokens.focus(colors), isFocused: isFocused && isEnabled))
            .scaleEffect(pressed && motion.moves ? 0.98 : 1)
            .animation(motion.movement(Tokens.Motion.crossfade), value: pressed)
            #if os(iOS)
            .contentShape(.hoverEffect, shape)
            .hoverEffect(.highlight)
            #endif
    }
}

// MARK: Section header

/// The header of a group in a list: the title (in danger for Overdue), the count, an action, and a chevron that folds
/// the group. VoiceOver: "Overdue, 2 tasks, heading, expanded. Button." HIG: Lists and tables.
public struct InkSectionHeader: View {
    private let title: Text
    private let count: Text?
    private let isOverdue: Bool
    @Binding private var isExpanded: Bool
    private let foldable: Bool
    private let actionLabel: Text?
    private let action: (() -> Void)?

    @Environment(\.inkColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    /// - Parameters:
    ///   - isExpanded: nil for a header that doesn't fold.
    ///   - actionLabel: a verb for the action in the header (Move to today).
    public init(
        _ title: Text,
        count: Text? = nil,
        isOverdue: Bool = false,
        isExpanded: Binding<Bool>? = nil,
        actionLabel: Text? = nil,
        action: (() -> Void)? = nil
    ) {
        self.title = title
        self.count = count
        self.isOverdue = isOverdue
        _isExpanded = isExpanded ?? .constant(true)
        foldable = isExpanded != nil
        self.actionLabel = actionLabel
        self.action = action
    }

    public var body: some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        HStack(spacing: Tokens.Spacing.s2) {
            Button {
                guard foldable else { return }
                withAnimation(motion.change(Tokens.Motion.panel)) { isExpanded.toggle() }
            } label: {
                HStack(spacing: Tokens.Spacing.s2) {
                    title
                        .font(.headline)
                        .foregroundStyle(isOverdue ? SectionHeaderTokens.overdue(colors) : SectionHeaderTokens.title(colors))
                    if let count {
                        count.font(.subheadline).foregroundStyle(SectionHeaderTokens.count(colors)).monospacedDigit()
                    }
                    if foldable {
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SectionHeaderTokens.chevron(colors))
                            .rotationEffect(.degrees(isExpanded ? 0 : -90))
                            .accessibilityHidden(true)
                    }
                }
                .frame(minHeight: motion.hitTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!foldable)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(foldable ? Text(isExpanded ? "expanded" : "collapsed") : Text(verbatim: ""))
            Spacer(minLength: Tokens.Spacing.s2)
            if let actionLabel, let action {
                Button(action: action) {
                    actionLabel.font(.subheadline.weight(.semibold)).foregroundStyle(SectionHeaderTokens.action(colors))
                        .frame(minHeight: motion.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .textCase(nil)
    }
}

/// The small muted title over a rounded group of Settings rows.
public struct InkSettingsGroupHeader: View {
    private let title: Text

    @Environment(\.inkColors) private var colors

    public init(_ title: Text) {
        self.title = title
    }

    public var body: some View {
        title
            .font(.footnote.weight(.semibold))
            .foregroundStyle(SectionHeaderTokens.small(colors))
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: Popover, Sheet, Side panel

public extension View {
    /// The design system's Popover: the system's popover (an arrow on iPad, kept a popover on iPhone too), with a solid
    /// `popover-panel` and, in high contrast and e-ink, a 1 pt `popover-edge`. HIG: Popovers.
    func inkPopover<Content: View>(
        isPresented: Binding<Bool>,
        arrowEdge: Edge = .top,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        modifier(InkPopoverPresenter(isPresented: isPresented, arrowEdge: arrowEdge, panel: content))
    }

    /// The design system's Sheet: the system's sheet with a solid `sheet-container`, the form size on iPad, and
    /// Cancel and Done in `sheet-action`. HIG: Sheets.
    func inkSheet<Content: View>(
        isPresented: Binding<Bool>,
        detents: Set<PresentationDetent> = [.large],
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        modifier(InkSheetPresenter(isPresented: isPresented, detents: detents, sheet: content))
    }

    /// The design system's Side panel: the system's inspector (a trailing column on iPad, a sheet on iPhone) with a
    /// `side-panel-pane` background. HIG: Inspectors (sidebars and panels).
    func inkSidePanel<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(InkSidePanelPresenter(isPresented: isPresented, panel: content))
    }
}

/// Whether a theme needs the drawn edge the system's material would otherwise give.
func inkNeedsEdge(_ colors: Tokens.Color) -> Bool {
    // Lumen gives the high-contrast themes the same surface and text as light and dark; their outline is what differs.
    [Tokens.hcLight, Tokens.hcDark, Tokens.eink].contains {
        $0.surface == colors.surface && $0.onSurface == colors.onSurface && $0.outline == colors.outline
    }
}

private struct InkPopoverPresenter<Panel: View>: ViewModifier {
    @Binding var isPresented: Bool
    let arrowEdge: Edge
    let panel: () -> Panel

    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        content.popover(isPresented: $isPresented, arrowEdge: arrowEdge) {
            panel()
                .padding(Tokens.Spacing.s4)
                .foregroundStyle(PopoverTokens.text(colors))
                .tint(PopoverTokens.action(colors))
                .overlay {
                    if inkNeedsEdge(colors) {
                        Rectangle().strokeBorder(PopoverTokens.edge(colors), lineWidth: 1).accessibilityHidden(true)
                    }
                }
                .presentationCompactAdaptation(.popover)
                .presentationBackground(PopoverTokens.panel(colors))
        }
    }
}

private struct InkSheetPresenter<Sheet: View>: ViewModifier {
    @Binding var isPresented: Bool
    let detents: Set<PresentationDetent>
    let sheet: () -> Sheet

    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented) {
            sheet()
                .foregroundStyle(SheetTokens.body(colors))
                .tint(SheetTokens.action(colors))
                .presentationDetents(detents)
                .presentationDragIndicator(detents.count > 1 ? .visible : .automatic)
                .presentationBackground(SheetTokens.container(colors))
                .presentationSizing(.form)
        }
    }
}

private struct InkSidePanelPresenter<Panel: View>: ViewModifier {
    @Binding var isPresented: Bool
    let panel: () -> Panel

    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        content.inspector(isPresented: $isPresented) {
            panel()
                .foregroundStyle(SidePanelTokens.text(colors))
                .tint(SidePanelTokens.action(colors))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(SidePanelTokens.pane(colors))
                .overlay(alignment: .leading) {
                    Rectangle().fill(SidePanelTokens.edge(colors)).frame(width: 1).accessibilityHidden(true)
                }
                .presentationBackground(SidePanelTokens.pane(colors))
        }
    }
}

/// An option tile inside a popover (paper color, page flow): `popover-option` with the 2 pt `popover-selected-edge`
/// when chosen.
public struct InkPopoverOption<Label: View>: View {
    private let isSelected: Bool
    private let action: () -> Void
    private let label: Label

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink

    public init(isSelected: Bool, action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.isSelected = isSelected
        self.action = action
        self.label = label()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        Button(action: action) {
            label
                .foregroundStyle(PopoverTokens.optionIcon(colors))
                .frame(minWidth: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget, minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget)
                .background(shape.fill(PopoverTokens.option(colors)))
                .overlay { if isSelected { shape.strokeBorder(PopoverTokens.selectedEdge(colors), lineWidth: 2) } }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
