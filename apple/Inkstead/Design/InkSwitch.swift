// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The design system's Switch: off is a `surface-sunken` track with an
/// `outline-strong` border and knob, on is an `accent` track with an
/// `on-accent` knob. The system switch only takes a tint for the on track, so
/// its off track (about 1.3:1 light, 1.6:1 dark) and its white knob on the dark
/// theme's light accent (2:1) can't reach 3:1. `inkThemed()` makes this the
/// style of every `Toggle`; a toggle with its own style (`.button`) keeps it.
/// Screen readers get the system switch through `accessibilityRepresentation`.
struct InkSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        InkSwitch(configuration: configuration)
    }
}

extension ToggleStyle where Self == InkSwitchStyle {
    static var inkSwitch: InkSwitchStyle { InkSwitchStyle() }
}

private struct InkSwitch: View {
    let configuration: ToggleStyleConfiguration

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.labelsVisibility) private var labelsVisibility

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            if labelsVisibility != .hidden {
                configuration.label
                Spacer(minLength: 0)
            }
            Button {
                withAnimation(InkMotion.animation(Tokens.Motion.select)) { configuration.isOn.toggle() }
            } label: {
                EmptyView()
            }
            .buttonStyle(InkSwitchTrack(on: configuration.isOn))
            .opacity(isEnabled ? 1 : 0.5)
        }
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.switch)
        }
    }
}

/// The track and knob, as the Switch page draws them in each state: off, on,
/// and pressed, where the knob widens toward the middle of the track. Keyboard
/// focus is the system ring in the tint, which is the `focus-ring` token.
private struct InkSwitchTrack: ButtonStyle {
    let on: Bool

    @Environment(\.inkColors) private var colors

    // The system switch's size, so rows keep their layout.
    private static let trackSize = CGSize(width: 51, height: 31)
    private static let knobInset: CGFloat = 3
    private static let pressedWidening: CGFloat = 6
    private static let edgeWidth: CGFloat = 1.5

    func makeBody(configuration: Configuration) -> some View {
        let knob = Self.trackSize.height - 2 * Self.knobInset
        return Capsule()
            .fill(on ? colors.accent : colors.surfaceSunken)
            .overlay { Capsule().strokeBorder(on ? colors.accent : colors.outlineStrong, lineWidth: Self.edgeWidth) }
            .overlay(alignment: on ? .trailing : .leading) {
                Capsule()
                    .fill(on ? colors.onAccent : colors.outlineStrong)
                    .frame(width: knob + (configuration.isPressed ? Self.pressedWidening : 0), height: knob)
                    .padding(Self.knobInset)
            }
            .animation(InkMotion.animation(Tokens.Motion.select), value: configuration.isPressed)
            .frame(width: Self.trackSize.width, height: Self.trackSize.height)
            .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
    }
}
