// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// How the tray's row fits a window too narrow for it (iPad Split View and Slide Over; Ali's
/// open question, 28 Nov). `more`: the last tools move into More tools until the row fits,
/// the HIG's advice for toolbars. `scroll`: the row scrolls sideways, as before.
///
/// DEBUG builds pick one with the launch argument `-tray.narrowMode more|scroll`, so both can be
/// seen side by side; every other build uses `more`.
enum TrayNarrowMode: String {
    case more
    case scroll

    static let current: TrayNarrowMode = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-tray.narrowMode"), index + 1 < args.count,
           let mode = TrayNarrowMode(rawValue: args[index + 1]) {
            return mode
        }
        #endif
        return .more
    }()
}
