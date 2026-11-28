// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Fixes for writing that stutters (#182), off unless the app is started with
/// `-perf.strokeSplits`, so a device trace can compare the same build with and without them
/// (docs/perf/ipad-check.md, step g). Not to be turned on for everyone without those numbers.
enum StrokeSplits {
    static let on = ProcessInfo.processInfo.arguments.contains("-perf.strokeSplits")
}
