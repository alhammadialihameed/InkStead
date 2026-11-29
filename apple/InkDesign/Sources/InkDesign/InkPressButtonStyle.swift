// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// A button that draws only its own label (in the element's tokens, disabled colors included) with the press scale:
/// unlike `.plain` it doesn't fade a disabled button, since disabled uses on-surface-disabled, never opacity (#237).
///
/// With `pressedFill` (bar buttons) it also fills the element's pressed highlight (`ToolButtonTokens.highlight`,
/// surface-sunken) behind the label while pressed: a press shows at once and without motion, so also with Reduce
/// Motion and on e-ink, where the scale is off (HIG: Buttons; #183, 2026-11-28).
struct InkPressButtonStyle: ButtonStyle {
    var pressedFill = false

    func makeBody(configuration: Configuration) -> some View {
        InkPressButtonBody(configuration: configuration, pressedFill: pressedFill)
    }
}

private struct InkPressButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let pressedFill: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        configuration.label
            .background {
                if pressedFill && configuration.isPressed {
                    RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(ToolButtonTokens.highlight(colors))
                }
            }
            .scaleEffect(configuration.isPressed && motion.moves ? 0.96 : 1)
            .animation(motion.movement(Tokens.Motion.select), value: configuration.isPressed)
    }
}
