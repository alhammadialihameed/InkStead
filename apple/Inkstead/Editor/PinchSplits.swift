// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Splits for the late frames after a pinch (#181: 33 to 49 ms on the simulator, then UIKit's focus pass about every
/// 2 s, #261), off unless the app is started with `-perf.pinchSplits`, so a device trace can measure the same build
/// with and without them (docs/perf/ipad-check.md). Not to be turned on for everyone without those numbers.
enum PinchSplits {
    static let on = ProcessInfo.processInfo.arguments.contains("-perf.pinchSplits")
}
