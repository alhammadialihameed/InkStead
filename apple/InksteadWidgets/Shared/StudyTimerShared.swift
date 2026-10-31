// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(ActivityKit)
import ActivityKit
import Foundation

/// The study timer's Live Activity (LRN-09): compiled into the app, which
/// starts and updates it, and the widget extension, which draws it.
struct StudyTimerAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// `focus`, `short-break`, `long-break` or `stopwatch`.
        var phase: String
        /// The phase's end; the countdown is drawn by the system from it.
        var endsAt: Date
        /// Set while paused: the time left then.
        var pausedRemaining: TimeInterval?
        var block: Int
        var longEvery: Int
    }

    var subject: String
    /// Localized words the extension shows (it has no study strings table).
    var focusTitle: String
    var breakTitle: String
    var pausedTitle: String
}
#endif
