// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The launch arguments every UI test starts from, so a test finds the app
/// the same way whatever ran before it: a new library on this device with
/// only the sample, one interface language, no crash reports waiting, past
/// the first run, and no contextual tips (flow 11) over what a test taps.
///
/// Without them a test met what the one before it left behind: the language
/// is a synced setting kept in the library, so after an Arabic test the next
/// one opened in Arabic; and after SafeModeUITests the crash prompt covered
/// the welcome and the settings.
enum UITestLaunch {
    static func fresh(language: String = "en", firstRunDone: Bool = true, keepCrashes: Bool = false, tips: Bool = false) -> [String] {
        // `-ui.quietLogs`: no log line or signpost per frame or per measured call (Perf.quiet).
        // `-perf.noWarmEditor`: no editor built out of sight after launch (EditorWarmUp), which would move
        // the timing of what a test does in its first seconds.
        // `-library.aiCard NO`: no "Turn on AI features" card on the library home (flow 14) above what a test taps.
        // Both phone shells remember their last tab. A restored Search can put the keyboard over the tab bar.
        var arguments = ["-lumen.fresh", "-ui.quietLogs", "-perf.noWarmEditor", "-library.reset", "-library.readyCard", "NO", "-library.aiCard", "NO", "-phone.lastTab", "notes", "-lumen.phone.lastTab", "notes", "-ui.tips", tips ? "YES" : "NO",
                         "-ui.language", language, "-AppleLanguages", "(\(language))", "-AppleLocale", language]
        // Opt in only for full-design review captures. Classic and isolated flag tests stay independent.
        let environment = ProcessInfo.processInfo.environment
        if environment["SCREENSHOT_LUMEN_ALL"] == "1", environment["SCREENSHOT_DIR"]?.isEmpty == false {
            arguments.append("-lumen.all")
        }
        if !keepCrashes {
            arguments.append("-crash.reset")
        }
        if firstRunDone {
            arguments += ["-ui.onboarding.completed", "YES"]
        }
        return arguments
    }

    /// Turns the app's os_log off for a UI test (`OS_ACTIVITY_MODE=disable`). XCTest logs from
    /// inside the app for every element whose attributes it fetches during a query; on the iPad
    /// simulator that got the process quarantined for its logging volume, and XCTest's own
    /// runtime-issue callback then crashed the app (`__LIBTRACE_CLIENT_QUARANTINED_DUE_TO_HIGH_LOGGING_VOLUME__`,
    /// Formula, NoteMenu and Perf UI tests). Not for PerfUITests: its metrics are signposts.
    static func silenceLogs(_ app: XCUIApplication) {
        app.launchEnvironment["OS_ACTIVITY_MODE"] = "disable"
    }
}
