// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// The Switch (design/elements/switch.json, group 1 Controls). Apple step: own style, a SwiftUI Toggle with
// InkSwitchStyle in the iOS switch shape. The system off track (systemFill, 1.27:1 light, 1.56:1 dark) can't be
// colored, so the style draws the track, edge and knob from the element tokens in all six themes, and keeps the system
// switch for VoiceOver (`accessibilityRepresentation`): "Show streak, switch button, off. Double-tap to toggle
// setting." HIG: Toggles (a switch for an immediate on/off, at the trailing end of the row).

/// The design system's Switch as a `ToggleStyle`. The app makes it the style of every `Toggle` (`inkThemed()`), so a
/// screen writes a plain `Toggle("Show streak", isOn: $streak)`.
public struct InkSwitchStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        InkSwitchRow(configuration: configuration)
    }
}

public extension ToggleStyle where Self == InkSwitchStyle {
    /// The design system's Switch.
    static var inkSwitch: InkSwitchStyle { InkSwitchStyle() }
}

/// The colors of one state, each from its element token (`switch-…`). On has no edge: the filled track is the mark.
struct InkSwitchLook: Equatable {
    let track: Color
    let edge: Color?
    let knob: Color
    let label: Color

    static func of(on: Bool, enabled: Bool, _ c: Tokens.Color) -> InkSwitchLook {
        switch (enabled, on) {
        case (true, false):
            InkSwitchLook(track: SwitchTokens.trackOff(c), edge: SwitchTokens.edgeOff(c), knob: SwitchTokens.knobOff(c), label: SwitchTokens.label(c))
        case (true, true):
            InkSwitchLook(track: SwitchTokens.trackOn(c), edge: nil, knob: SwitchTokens.knobOn(c), label: SwitchTokens.label(c))
        case (false, false):
            InkSwitchLook(
                track: SwitchTokens.trackDisabled(c), edge: SwitchTokens.edgeDisabled(c),
                knob: SwitchTokens.knobDisabledOff(c), label: SwitchTokens.labelDisabled(c)
            )
        case (false, true):
            InkSwitchLook(
                track: SwitchTokens.trackDisabledOn(c), edge: nil,
                knob: SwitchTokens.knobDisabledOn(c), label: SwitchTokens.labelDisabled(c)
            )
        }
    }
}

/// The system switch's size, so rows keep their layout.
enum InkSwitchMetrics {
    static let track = CGSize(width: 51, height: 31)
    static let knobInset: CGFloat = 3
    /// Pressing widens the knob toward the middle of the track.
    static let pressedWidening: CGFloat = 6
    static let edgeWidth: CGFloat = 1.5
    static var knob: CGFloat { track.height - 2 * knobInset }
}

/// The track, edge and knob in one state. The style draws it live; the gallery and the tests draw each state.
struct InkSwitchTrack: View {
    let on: Bool
    var enabled = true
    var pressed = false
    var focused = false
    /// iOS's Settings › Accessibility › On/Off Labels.
    var onOffLabels = false

    @Environment(\.inkColors) private var colors

    var body: some View {
        let look = InkSwitchLook.of(on: on, enabled: enabled, colors)
        let metrics = InkSwitchMetrics.self
        Capsule()
            .fill(look.track)
            .overlay {
                if let edge = look.edge {
                    Capsule().strokeBorder(edge, lineWidth: metrics.edgeWidth)
                }
            }
            .overlay {
                if onOffLabels {
                    onOffLabel(look.knob)
                }
            }
            // Trailing follows the layout direction: on is the left in Arabic.
            .overlay(alignment: on ? .trailing : .leading) {
                Capsule()
                    .fill(look.knob)
                    .frame(width: metrics.knob + (pressed ? metrics.pressedWidening : 0), height: metrics.knob)
                    .padding(metrics.knobInset)
            }
            .frame(width: metrics.track.width, height: metrics.track.height)
            .modifier(InkFocusRing(shape: Capsule(), color: SwitchTokens.focus(colors), isFocused: focused))
    }

    /// As iOS draws them: a bar on the on side, a ring on the off side, in the knob's color (3:1 on its track).
    private func onOffLabel(_ color: Color) -> some View {
        HStack {
            if on {
                Capsule().fill(color).frame(width: 1.5, height: 10)
                Spacer(minLength: 0)
            } else {
                Spacer(minLength: 0)
                Circle().strokeBorder(color, lineWidth: 1.5).frame(width: 9, height: 9)
            }
        }
        .padding(.horizontal, 10)
        .accessibilityHidden(true)
    }
}

/// A row with its label at the leading end and the switch at the trailing end. A tap anywhere on the row flips it; so
/// do a tap or a drag of the knob, and Space with a keyboard.
struct InkSwitchRow: View {
    let configuration: ToggleStyleConfiguration

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.labelsVisibility) private var labelsVisibility
    @Environment(\.inkColors) private var colors
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    /// From the middle of the label's first line down to its baseline, so the switch stays centered on the first line
    /// when the label wraps at large text sizes.
    @ScaledMetric(relativeTo: .body) private var baselineBelowLineCenter: CGFloat = 5.5
    @State private var onOffLabels = false

    private var motion: InkElementMotion {
        InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
    }

    var body: some View {
        let baselineBelowLineCenter = baselineBelowLineCenter
        return HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
            if labelsVisibility != .hidden {
                configuration.label
                    .foregroundStyle(InkSwitchLook.of(on: configuration.isOn, enabled: isEnabled, colors).label)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button(action: flip) { EmptyView() }
                .buttonStyle(InkSwitchButton(on: configuration.isOn, onOffLabels: onOffLabels, motion: motion))
                .focusEffectDisabled()
                .highPriorityGesture(DragGesture(minimumDistance: 6).onEnded(drag))
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + baselineBelowLineCenter }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if labelsVisibility != .hidden { flip() }
        }
        .sensoryFeedback(.selection, trigger: configuration.isOn)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.switch)
        }
        .onAppear { onOffLabels = Self.systemOnOffLabels }
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.onOffSwitchLabelsDidChangeNotification)) { _ in
            onOffLabels = Self.systemOnOffLabels
        }
        #endif
    }

    private func flip() {
        guard isEnabled else { return }
        withAnimation(motion.change(Tokens.Motion.select)) { configuration.isOn.toggle() }
    }

    /// Dragging the knob toward the trailing end turns the switch on, toward the leading end off.
    private func drag(_ value: DragGesture.Value) {
        guard isEnabled else { return }
        let towardTrailing = layoutDirection == .rightToLeft ? value.translation.width < 0 : value.translation.width > 0
        guard towardTrailing != configuration.isOn else { return }
        withAnimation(motion.change(Tokens.Motion.select)) { configuration.isOn = towardTrailing }
    }

    private static var systemOnOffLabels: Bool {
        #if os(iOS)
        UIAccessibility.isOnOffSwitchLabelsEnabled
        #else
        false
        #endif
    }
}

private struct InkSwitchButton: ButtonStyle {
    let on: Bool
    let onOffLabels: Bool
    let motion: InkElementMotion

    func makeBody(configuration: Configuration) -> some View {
        InkSwitchButtonBody(on: on, pressed: configuration.isPressed, onOffLabels: onOffLabels, motion: motion)
    }
}

private struct InkSwitchButtonBody: View {
    let on: Bool
    let pressed: Bool
    let onOffLabels: Bool
    let motion: InkElementMotion

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        InkSwitchTrack(on: on, enabled: isEnabled, pressed: pressed, focused: isFocused, onOffLabels: onOffLabels)
            .animation(motion.change(Tokens.Motion.select), value: pressed)
            .animation(motion.change(Tokens.Motion.select), value: on)
            .frame(minWidth: motion.hitTarget, minHeight: motion.hitTarget)
            .contentShape(Rectangle())
    }
}
