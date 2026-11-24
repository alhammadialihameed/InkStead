// SPDX-License-Identifier: GPL-3.0-or-later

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
        var arguments = ["-ui.quietLogs", "-library.reset", "-library.readyCard", "NO", "-ui.tips", tips ? "YES" : "NO",
                         "-ui.language", language, "-AppleLanguages", "(\(language))", "-AppleLocale", language]
        if !keepCrashes {
            arguments.append("-crash.reset")
        }
        if firstRunDone {
            arguments += ["-ui.onboarding.completed", "YES"]
        }
        return arguments
    }
}
