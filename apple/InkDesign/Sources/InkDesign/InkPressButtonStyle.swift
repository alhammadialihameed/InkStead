// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// A button that draws only its own label (in the element's tokens, disabled colors included) with the press scale:
/// unlike `.plain` it doesn't fade a disabled button, since disabled uses on-surface-disabled, never opacity (#237).
struct InkPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        InkPressButtonBody(configuration: configuration)
    }
}

private struct InkPressButtonBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        configuration.label
            .scaleEffect(configuration.isPressed && motion.moves ? 0.96 : 1)
            .animation(motion.movement(Tokens.Motion.select), value: configuration.isPressed)
    }
}
