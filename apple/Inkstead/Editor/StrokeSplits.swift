// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Fixes for writing that stutters and for scrolling that turns into "Straight line" (#182; Ali's remark "every
/// time I want to scroll, it says straight line and touches the page"), off unless the app is started with
/// `-perf.strokeSplits`, so a device trace can compare the same build with and without them
/// (docs/perf/ipad-check.md, step g). Not to be turned on for everyone without those numbers.
enum StrokeSplits {
    static let on = ProcessInfo.processInfo.arguments.contains("-perf.strokeSplits")
}
