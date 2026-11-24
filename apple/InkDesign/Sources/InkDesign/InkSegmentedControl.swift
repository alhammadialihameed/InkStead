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

    public var id: Value { value }

    public init(_ value: Value, _ title: Text, systemImage: String? = nil) {
        self.value = value
        self.title = title
        self.systemImage = systemImage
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
    @Environment(\.inkEInk) private var eink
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
        InkElementMotion(reduced: systemReduceMotion || appReduceMotion, eink: eink)
    }

    public var body: some View {
        // At the largest text sizes four segments no longer fit: the choice becomes a menu.
        if dynamicTypeSize.isAccessibilitySize && segments.count > 3 {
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
            .background(Capsule().fill(SegmentedControlTokens.track(colors)))
            .sensoryFeedback(.selection, trigger: selection)
            // VoiceOver and UI tests get the system segmented control: "Pages, button, selected, 1 of 3".
            .accessibilityRepresentation {
                Picker(selection: $selection) {
                    ForEach(segments) { segment in
                        if let systemImage = segment.systemImage {
                            Label { segment.title } icon: { Image(systemName: systemImage) }.tag(segment.value)
                        } else {
                            segment.title.tag(segment.value)
                        }
                    }
                } label: {
                    label
                }
                .pickerStyle(.segmented)
            }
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
    }
}

enum InkSegmentedMetrics {
    static let inset: CGFloat = 2
    static let edgeWidth: CGFloat = 1
}

/// The colors of one segment, each from its element token (`segmented-control-…`).
struct InkSegmentLook: Equatable {
    let thumb: Color?
    let edge: Color?
    let label: Color

    static func of(chosen: Bool, enabled: Bool, _ c: Tokens.Color) -> InkSegmentLook {
        switch (enabled, chosen) {
        case (true, true):
            InkSegmentLook(thumb: SegmentedControlTokens.thumb(c), edge: SegmentedControlTokens.edge(c), label: SegmentedControlTokens.labelSelected(c))
        case (true, false):
            InkSegmentLook(thumb: nil, edge: nil, label: SegmentedControlTokens.label(c))
        case (false, true):
            InkSegmentLook(
                thumb: SegmentedControlTokens.thumb(c), edge: SegmentedControlTokens.edgeDisabled(c),
                label: SegmentedControlTokens.labelDisabled(c)
            )
        case (false, false):
            InkSegmentLook(thumb: nil, edge: nil, label: SegmentedControlTokens.labelDisabled(c))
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

    var body: some View {
        let look = InkSegmentLook.of(chosen: chosen, enabled: enabled, colors)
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
                    thumbShape(shape, fill: fill, edge: look.edge)
                }
            }
            .contentShape(shape)
            .modifier(InkFocusRing(shape: shape, color: SegmentedControlTokens.focus(colors), isFocused: focused))
            .scaleEffect(pressed && !chosen ? 0.97 : 1)
    }

    @ViewBuilder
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
