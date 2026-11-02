// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The rules for a compact width (M9): an iPhone, or an iPad window in a
/// narrow Split View or Stage Manager size. The same on Android and HarmonyOS
/// (design/phone.md), so they live in one place and the tests can check them.
enum PhoneLayout {
    /// How many tools the phone's pen button fans out, not counting More
    /// tools: with More, the pen box and the pen button itself that is as
    /// many 36 pt buttons as fit across a 393 pt iPhone. Android and HarmonyOS
    /// keep seven, their tray has no pen box button.
    static let maxTools = 6

    /// Where the toolbar goes. A phone has no room for a docked bar or a side
    /// rail next to the page, so it floats; the device's own choice comes back
    /// at a regular width.
    static func placement(_ chosen: ToolbarPlacement, isCompact: Bool) -> ToolbarPlacement {
        isCompact ? .floating : chosen
    }

    /// The tools the phone's pen button fans out: the device's toolbar in its
    /// order, at most `maxTools` of them, then More tools, which is always
    /// there so every tool stays in reach.
    static func fanTools(_ tools: [ToolbarTool]) -> [ToolbarTool] {
        Array(tools.filter { $0 != .more }.prefix(maxTools)) + [.more]
    }

    /// Whether two tabs can sit side by side or one float over the others.
    /// At a compact width only the front tab shows.
    static func allowsSplit(isCompact: Bool) -> Bool { !isCompact }

    /// The smallest library tile; a phone takes smaller ones.
    static func tileMinimum(isCompact: Bool) -> CGFloat { isCompact ? 104 : 132 }
}
