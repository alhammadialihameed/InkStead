// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Segmented control (design/elements/segmented-control.json, group 1 Controls). Apple step 4, own control. The
// page's step 3 (UISegmentedControl) has no color API for the thumb's 1 pt edge, which is the selection mark at 3:1;
// the page draws it in a selected background image, but once a UISegmentedControl has background images UIKit draws it
// the pre-iOS 13 way and the thumb no longer slides, the case in which the page says to move to an own control. Two to
// four choices of one kind, exactly one chosen, applied at once. HIG: Segmented controls.

/// One choice of a segmented control: a short noun, or an icon whose name the screen reader reads.
public struct InkSegment<Value: Hashable>: Identifiable {
    public let value: Value
    let title: Text
    let systemImage: String?
    /// What the screen reader says when the title is a sign it can't read: "1.25 times speed" for `1.25×`.
    let spokenTitle: Text?

    public var id: Value { value }

    public init(_ value: Value, _ title: Text, systemImage: String? = nil, spokenTitle: Text? = nil) {
        self.value = value
        self.title = title
        self.systemImage = systemImage
        self.spokenTitle = spokenTitle
    }

    public init(_ value: Value, _ titleKey: LocalizedStringKey, systemImage: String? = nil) {
        self.init(value, Text(titleKey), systemImage: systemImage)
    }
}

/// The design system's Segmented control: `InkSegmentedControl("View", selection: $layout, segments: [...])`.
public struct InkSegmentedControl<Value: Hashable>: View {
    @Binding private var selection: Value
    private let label: Text
    private let segments: [InkSegment<Value>]

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink
    @Environment(\.inkSegmentPalette) private var palette
    @Namespace private var thumb

    public init(_ label: Text, selection: Binding<Value>, segments: [InkSegment<Value>]) {
        _selection = selection
        self.label = label
        self.segments = segments
    }

    public init(_ labelKey: LocalizedStringKey, selection: Binding<Value>, segments: [InkSegment<Value>]) {
        self.init(Text(labelKey), selection: selection, segments: segments)
    }

    private var motion: InkElementMotion {
        InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
    }

    public var body: some View {
        // At the accessibility text sizes three segments (or more) no longer fit with their words whole: the choice
        // becomes a menu (eraser modes, Where, Orientation, Line, Connectors truncated at AX5).
        if dynamicTypeSize.isAccessibilitySize && segments.count > 2 {
            Picker(selection: $selection) {
                ForEach(segments) { segment in segment.title.tag(segment.value) }
            } label: {
                label
            }
            .pickerStyle(.menu)
        } else {
            HStack(spacing: 0) {
                ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                    button(segment, index: index)
                }
            }
            .padding(InkSegmentedMetrics.inset)
            .background(Capsule().fill(palette.track(colors)))
            .sensoryFeedback(.selection, trigger: selection)
            // Each segment is a button: "Pages, button, selected, 1 of 3". A system Picker as the accessibility
            // representation reports zero-width segments on iOS 18, so the buttons speak for themselves.
            .accessibilityElement(children: .contain)
            .accessibilityLabel(label)
        }
    }

    private func button(_ segment: InkSegment<Value>, index: Int) -> some View {
        let chosen = segment.value == selection
        return Button {
            withAnimation(motion.change(Tokens.Motion.select)) { selection = segment.value }
        } label: {
            Group {
                if let systemImage = segment.systemImage {
                    Label { segment.title } icon: { Image(systemName: systemImage) }
                        .labelStyle(.iconOnly)
                } else {
                    segment.title
                }
            }
        }
        .buttonStyle(InkSegmentButton(chosen: chosen, thumb: motion.moves ? thumb : nil, motion: motion))
        .focusEffectDisabled()
        .accessibilityLabel(segment.spokenTitle ?? segment.title)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityValue(Text("\(index + 1) of \(segments.count)"))
    }
}

enum InkSegmentedMetrics {
    static let inset: CGFloat = 2
    static let edgeWidth: CGFloat = 1
}

/// Whose element tokens a segmented row draws with: the Segmented control's, or the Tabs' (the same control on iPad
/// and iPhone, by the Tabs page).
struct InkSegmentPalette: Sendable {
    let track: @Sendable (Tokens.Color) -> Color
    let thumb: @Sendable (Tokens.Color) -> Color
    let edge: @Sendable (Tokens.Color) -> Color
    let edgeDisabled: @Sendable (Tokens.Color) -> Color
    let label: @Sendable (Tokens.Color) -> Color
    let labelSelected: @Sendable (Tokens.Color) -> Color
    let labelDisabled: @Sendable (Tokens.Color) -> Color
    let focus: @Sendable (Tokens.Color) -> Color

    static let segmented = InkSegmentPalette(
        track: SegmentedControlTokens.track, thumb: SegmentedControlTokens.thumb, edge: SegmentedControlTokens.edge,
        edgeDisabled: SegmentedControlTokens.edgeDisabled, label: SegmentedControlTokens.label,
        labelSelected: SegmentedControlTokens.labelSelected, labelDisabled: SegmentedControlTokens.labelDisabled,
        focus: SegmentedControlTokens.focus
    )

    /// The Tabs page has no disabled edge: a disabled thumb's edge is the disabled label color, as for segments.
    static let tabs = InkSegmentPalette(
        track: TabsTokens.track, thumb: TabsTokens.thumb, edge: TabsTokens.edge, edgeDisabled: TabsTokens.labelDisabled,
        label: TabsTokens.label, labelSelected: TabsTokens.labelSelected, labelDisabled: TabsTokens.labelDisabled,
        focus: TabsTokens.focus
    )
}

private struct InkSegmentPaletteKey: EnvironmentKey {
    static let defaultValue = InkSegmentPalette.segmented
}

extension EnvironmentValues {
    var inkSegmentPalette: InkSegmentPalette {
        get { self[InkSegmentPaletteKey.self] }
        set { self[InkSegmentPaletteKey.self] = newValue }
    }
}

/// The colors of one segment, each from its element token (`segmented-control-…` or `tabs-…`).
struct InkSegmentLook: Equatable {
    let thumb: Color?
    let edge: Color?
    let label: Color

    static func of(chosen: Bool, enabled: Bool, _ c: Tokens.Color, palette: InkSegmentPalette = .segmented) -> InkSegmentLook {
        switch (enabled, chosen) {
        case (true, true):
            InkSegmentLook(thumb: palette.thumb(c), edge: palette.edge(c), label: palette.labelSelected(c))
        case (true, false):
            InkSegmentLook(thumb: nil, edge: nil, label: palette.label(c))
        case (false, true):
            InkSegmentLook(thumb: palette.thumb(c), edge: palette.edgeDisabled(c), label: palette.labelDisabled(c))
        case (false, false):
            InkSegmentLook(thumb: nil, edge: nil, label: palette.labelDisabled(c))
        }
    }
}

/// One segment in one state. The control draws it live; the gallery and the tests draw each state.
struct InkSegmentBody<Content: View>: View {
    let content: Content
    let chosen: Bool
    var enabled = true
    var pressed = false
    var focused = false
    var thumb: Namespace.ID?

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.inkSegmentPalette) private var palette

    var body: some View {
        let look = InkSegmentLook.of(chosen: chosen, enabled: enabled, colors, palette: palette)
        let shape = Capsule()
        content
            .font(.subheadline.weight(chosen ? .semibold : .medium))
            .foregroundStyle(look.label)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Tokens.Spacing.s2)
            .frame(maxWidth: .infinity, minHeight: (eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget) - 2 * InkSegmentedMetrics.inset)
            .background {
                if let fill = look.thumb {
                    thumbShape(shape, fill: fill, edge: softEdges ? nil : look.edge)
                }
            }
            .contentShape(shape)
            .modifier(InkFocusRing(shape: shape, color: palette.focus(colors), isFocused: focused))
            .scaleEffect(pressed && !chosen ? 0.97 : 1)
    }

    @ViewBuilder
    @Environment(\.inkSoftControlEdges) private var softEdges

    private func thumbShape(_ shape: Capsule, fill: Color, edge: Color?) -> some View {
        let drawn = shape.fill(fill).overlay {
            if let edge { shape.strokeBorder(edge, lineWidth: InkSegmentedMetrics.edgeWidth) }
        }
        if let thumb {
            drawn.matchedGeometryEffect(id: "thumb", in: thumb)
        } else {
            drawn
        }
    }
}

private struct InkSegmentButton: ButtonStyle {
    let chosen: Bool
    let thumb: Namespace.ID?
    let motion: InkElementMotion

    func makeBody(configuration: Configuration) -> some View {
        InkSegmentButtonBody(label: configuration.label, chosen: chosen, pressed: configuration.isPressed, thumb: thumb, motion: motion)
    }
}

private struct InkSegmentButtonBody<Label: View>: View {
    let label: Label
    let chosen: Bool
    let pressed: Bool
    let thumb: Namespace.ID?
    let motion: InkElementMotion

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        InkSegmentBody(content: label, chosen: chosen, enabled: isEnabled, pressed: pressed && motion.moves, focused: isFocused, thumb: thumb)
            .animation(motion.movement(Tokens.Motion.crossfade), value: pressed)
    }
}

/// The design system's Tabs on iPad and iPhone: switches between whole views of one screen (Decks and Statistics in
/// Study). By the Tabs page it is the segmented control, drawn with the `tabs-…` tokens; the view below changes without
/// a push and crossfades (`InkTabs.viewTransition`). HIG: Segmented controls (to switch views within a screen).
public struct InkTabs<Value: Hashable>: View {
    @Binding private var selection: Value
    private let label: Text
    private let tabs: [InkSegment<Value>]

    public init(_ label: Text, selection: Binding<Value>, tabs: [InkSegment<Value>]) {
        _selection = selection
        self.label = label
        self.tabs = tabs
    }

    public var body: some View {
        InkSegmentedControl(label, selection: $selection, segments: tabs)
            .environment(\.inkSegmentPalette, .tabs)
    }

    /// How the view under the tabs changes: a crossfade in duration-short, at once in e-ink mode.
    public static var viewTransition: AnyTransition { .opacity }
}
