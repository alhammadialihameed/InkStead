// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import SwiftUI

/// Theme choice (UI-07): the order of the theme cards in Settings (flow 8).
enum AppTheme: String, CaseIterable, Identifiable {
    case light, paper, dark, system

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .system: "Match system"
        case .light: "Light"
        case .paper: "Paper"
        case .dark: "Dark"
        }
    }

    /// The forced scheme, or nil to follow the system. Paper is a light
    /// theme with its own warm colors.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light, .paper: .light
        case .dark: .dark
        }
    }
}

/// What Inkstead shows when it starts (flow 8, General).
enum StartupChoice: String, CaseIterable, Identifiable {
    case lastNotebook, library, newNote

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lastNotebook: L10n.tr("Last notebook")
        case .library: L10n.tr("Library")
        case .newNote: L10n.tr("New note")
        }
    }
}

/// What a start of the app does with the tabs of the last run.
enum StartupAction: Equatable {
    /// Opens the front tab, as the app always did.
    case openFrontTab
    /// Stays in the library; the tabs are kept for later.
    case stayInLibrary
    /// Writes a new quick note and opens it.
    case newNote
}

enum StartupRules {
    @MainActor static var coordinatesLaunchSheets: Bool {
        LumenFlags.shared.firstRun || LumenFlags.shared.extras || TestSwitches.hostsUnitTests
    }

    @MainActor static var waitingForWelcome: Bool {
        coordinatesLaunchSheets && FirstRun.shared.isShown
    }

    @MainActor static var launchSheetPending: Bool {
        waitingForWelcome || (coordinatesLaunchSheets && CrashCenter.shared.promptDue)
    }

    /// The startup choice applies once per launch, in the main window, and
    /// never over an item a window was opened for.
    static func action(_ choice: StartupChoice, hasFrontTab: Bool, isMainWindow: Bool, firstLoad: Bool,
                       launchSheetPending: Bool = false) -> StartupAction {
        // A launch sheet already covers the main library. Keep restored tabs available
        // without presenting an editor or capture sheet underneath it.
        if isMainWindow && launchSheetPending { return .stayInLibrary }
        guard isMainWindow, firstLoad else { return hasFrontTab ? .openFrontTab : .stayInLibrary }
        switch choice {
        case .lastNotebook: return hasFrontTab ? .openFrontTab : .stayInLibrary
        case .library: return .stayInLibrary
        case .newNote: return .newNote
        }
    }
}

/// Interface language (UI-08). "System" follows the device's per-app language.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, en, nl, ar

    var id: String { rawValue }

    static let supported = ["en", "nl", "ar"]

    /// Each language is named in itself, so a reader can always find their own.
    var title: LocalizedStringKey {
        switch self {
        case .system: "System language"
        case .en: "English"
        case .nl: "Nederlands"
        case .ar: "العربية"
        }
    }

    /// The language code that applies: the chosen one, or the best match
    /// for the device's preferred languages.
    var resolvedCode: String {
        if self != .system { return rawValue }
        return Bundle.preferredLocalizations(from: Self.supported, forPreferences: Locale.preferredLanguages).first ?? "en"
    }
}

/// App-wide settings: theme, language and dark pages. They are kept on this
/// device and, once a library is open, in the core's synced settings too
/// (SYN-10), so they follow the person to their other devices. The local copy
/// is the fallback when the core has none. Changes apply at once; the
/// language is also handed to the system for the next launch, so system menus
/// and alerts follow it too.
@Observable
final class AppSettings {
    static let shared = AppSettings()

    private static let themeKey = "ui.theme"
    private static let languageKey = "ui.language"
    private static let darkPagesKey = "ui.darkPages"
    private static let eyeComfortKey = "ui.eyeComfort"

    private let defaults: UserDefaults
    /// The language code, strings bundle and locale of the chosen language (`languageCode`, `stringsBundle`,
    /// `locale`), read on every string; made once and kept until the language or the system locale changes.
    @ObservationIgnored let languageCache = LanguageCache()
    @ObservationIgnored private var localeObserver: NSObjectProtocol?
    private(set) var theme: AppTheme
    private(set) var language: AppLanguage
    /// Pages turn dark with the dark theme. Off: pages stay white.
    private(set) var darkPages: Bool
    /// Eye comfort (M9): a warm tint with less blue light, maybe on a schedule.
    private(set) var eyeComfort: EyeComfortValue
    /// Flow 8: what opens when Inkstead starts.
    private(set) var startup: StartupChoice
    /// Flow 8: a notebook opens on the page it was left on.
    private(set) var resume: Bool
    /// Flow 8: nothing slides or scales, also when the system's Reduce
    /// Motion is off.
    private(set) var reduceMotion: Bool
    /// Flow 8: Reduce motion Off, which keeps Inkstead's own movement also
    /// when the system's Reduce Motion is on (System / On / Off).
    private(set) var reduceMotionOff: Bool
    /// Flow 8: highlight colors also carry a shape, so they are told apart
    /// by more than hue (spec 09 UI-22).
    private(set) var colorBlindMarks: Bool
    /// Flow 8: VoiceOver reads a page's recognized handwriting (spec 09 UI-20).
    private(set) var readHandwriting: Bool
    /// Flow 8: a two-finger tap on the page undoes, a three-finger tap redoes.
    private(set) var twoFingerTap: Bool
    private(set) var threeFingerTap: Bool
    /// Flow 8: the study streak shows in Study and after a review.
    private(set) var showStreak: Bool
    /// UI-20: the screen reader says the tool when it changes.
    private(set) var announceToolChanges: Bool
    /// UI-20: the screen reader says "New content from …" when another
    /// device adds to the page on screen.
    private(set) var announceRemoteChanges: Bool
    /// Flow 8: interface and Markdown text, in percent on top of the device's size.
    private(set) var textScale: Int
    /// Flow 8: how long a two- or three-finger tap on the page may take.
    private(set) var tapTimeout: TapTimeout
    /// Flow 8: the time of the daily study notification, or nil for none.
    private(set) var studyReminder: StudyReminderTime?

    /// The open library's synced settings, while one is attached.
    @ObservationIgnored private weak var synced: SyncBackend?
    /// The library's M10 settings (finger modifiers, fill), when a core is linked.
    var inkTools: InkToolsLibraryBackend? { synced as? InkToolsLibraryBackend }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        theme = AppTheme(rawValue: defaults.string(forKey: Self.themeKey) ?? "") ?? .system
        // A launch argument such as `-ui.language ar` lands in the defaults too,
        // which the UI tests use for the Arabic screenshots.
        language = AppLanguage(rawValue: defaults.string(forKey: Self.languageKey) ?? "") ?? .system
        darkPages = defaults.flag(Self.darkPagesKey, default: false)
        eyeComfort = DisplayRules.parseEyeComfort(defaults.string(forKey: Self.eyeComfortKey))
        startup = StartupChoice(rawValue: defaults.string(forKey: SyncedSetting.startup) ?? "") ?? .lastNotebook
        func flag(_ key: String, _ fallback: Bool) -> Bool { defaults.flag(key, default: fallback) }
        resume = flag(SyncedSetting.resume, true)
        reduceMotion = flag(SyncedSetting.reduceMotion, false)
        reduceMotionOff = flag(SyncedSetting.reduceMotionOff, false)
        colorBlindMarks = flag(SyncedSetting.colorBlindMarks, false)
        readHandwriting = flag(SyncedSetting.readHandwriting, true)
        twoFingerTap = flag(SyncedSetting.twoFingerTap, true)
        threeFingerTap = flag(SyncedSetting.threeFingerTap, true)
        showStreak = flag(SyncedSetting.showStreak, true)
        announceToolChanges = flag(SyncedSetting.announceToolChanges, true)
        announceRemoteChanges = flag(SyncedSetting.announceRemoteChanges, true)
        textScale = TextScale.clean(defaults.object(forKey: SyncedSetting.textScale) as? Int)
        tapTimeout = TapTimeout.from(ms: defaults.object(forKey: SyncedSetting.tapTimeout) as? Int)
        studyReminder = StudyReminderTime.decode(defaults.string(forKey: SyncedSetting.studyReminder))
        // System follows the device's languages and region: a change there makes the entry again.
        localeObserver = NotificationCenter.default.addObserver(
            forName: NSLocale.currentLocaleDidChangeNotification, object: nil, queue: nil
        ) { [languageCache] _ in languageCache.invalidate() }
    }

    deinit {
        if let localeObserver { NotificationCenter.default.removeObserver(localeObserver) }
    }

    // MARK: Text size, tap timeout and the study reminder (app-only round)

    func setTextScale(_ percent: Int) {
        applyTextScale(percent)
        push(SyncedSetting.textScale, String(textScale))
    }

    private func applyTextScale(_ percent: Int) {
        textScale = TextScale.clean(percent)
        defaults.set(textScale, forKey: SyncedSetting.textScale)
    }

    func setTapTimeout(_ choice: TapTimeout) {
        applyTapTimeout(choice)
        push(SyncedSetting.tapTimeout, String(choice.ms))
    }

    private func applyTapTimeout(_ choice: TapTimeout) {
        tapTimeout = choice
        defaults.set(choice.ms, forKey: SyncedSetting.tapTimeout)
    }

    /// Sets the reminder time and plans the notification on this device.
    func setStudyReminder(_ time: StudyReminderTime?) {
        applyStudyReminder(time)
        push(SyncedSetting.studyReminder, SyncedSetting.encode(StudyReminderTime.encode(time)))
    }

    private func applyStudyReminder(_ time: StudyReminderTime?) {
        studyReminder = time
        defaults.set(StudyReminderTime.encode(time), forKey: SyncedSetting.studyReminder)
    }

    // MARK: Flow 8 settings that follow you

    /// The synced on/off settings of flow 8 and their defaults.
    static let flagDefaults: [String: Bool] = [
        SyncedSetting.resume: true, SyncedSetting.reduceMotion: false, SyncedSetting.twoFingerTap: true,
        SyncedSetting.threeFingerTap: true, SyncedSetting.showStreak: true,
        SyncedSetting.announceToolChanges: true, SyncedSetting.announceRemoteChanges: true,
        SyncedSetting.reduceMotionOff: false, SyncedSetting.colorBlindMarks: false, SyncedSetting.readHandwriting: true,
    ]

    /// Reduce motion as System, On or Off: two flags, so a device that knows
    /// only the first still reads On.
    var motionChoice: A11yChoice { reduceMotion ? .on : (reduceMotionOff ? .off : .system) }

    func setMotionChoice(_ choice: A11yChoice) {
        setFlag(SyncedSetting.reduceMotion, choice == .on)
        setFlag(SyncedSetting.reduceMotionOff, choice == .off)
    }

    func setStartup(_ choice: StartupChoice) {
        startup = choice
        defaults.set(choice.rawValue, forKey: SyncedSetting.startup)
        push(SyncedSetting.startup, SyncedSetting.encode(choice.rawValue))
    }

    func flag(_ key: String) -> Bool {
        switch key {
        case SyncedSetting.resume: resume
        case SyncedSetting.reduceMotion: reduceMotion
        case SyncedSetting.reduceMotionOff: reduceMotionOff
        case SyncedSetting.colorBlindMarks: colorBlindMarks
        case SyncedSetting.readHandwriting: readHandwriting
        case SyncedSetting.twoFingerTap: twoFingerTap
        case SyncedSetting.threeFingerTap: threeFingerTap
        case SyncedSetting.showStreak: showStreak
        case SyncedSetting.announceToolChanges: announceToolChanges
        case SyncedSetting.announceRemoteChanges: announceRemoteChanges
        default: false
        }
    }

    func setFlag(_ key: String, _ on: Bool) {
        applyFlag(key, on)
        push(key, SyncedSetting.encode(on))
    }

    private func applyFlag(_ key: String, _ on: Bool) {
        switch key {
        case SyncedSetting.resume: resume = on
        case SyncedSetting.reduceMotion: reduceMotion = on
        case SyncedSetting.reduceMotionOff: reduceMotionOff = on
        case SyncedSetting.colorBlindMarks: colorBlindMarks = on
        case SyncedSetting.readHandwriting: readHandwriting = on
        case SyncedSetting.twoFingerTap: twoFingerTap = on
        case SyncedSetting.threeFingerTap: threeFingerTap = on
        case SyncedSetting.showStreak: showStreak = on
        case SyncedSetting.announceToolChanges: announceToolChanges = on
        case SyncedSetting.announceRemoteChanges: announceRemoteChanges = on
        default: return
        }
        defaults.set(on, forKey: key)
    }

    func setTheme(_ theme: AppTheme) {
        applyTheme(theme)
        push(SyncedSetting.theme, SyncedSetting.encode(theme.rawValue))
    }

    func setLanguage(_ language: AppLanguage) {
        applyLanguage(language)
        push(SyncedSetting.language, SyncedSetting.encode(language.rawValue))
    }

    func setDarkPages(_ on: Bool) {
        applyDarkPages(on)
        push(SyncedSetting.darkPages, SyncedSetting.encode(on))
    }

    func setEyeComfort(_ value: EyeComfortValue) {
        applyEyeComfort(value)
        push(SyncedSetting.eyeComfort, DisplayRules.eyeComfortJSON(value))
    }

    private func applyEyeComfort(_ value: EyeComfortValue) {
        eyeComfort = value
        defaults.set(DisplayRules.eyeComfortJSON(value), forKey: Self.eyeComfortKey)
        Task { @MainActor in EyeComfortOverlay.shared.refresh() }
    }

    private func applyTheme(_ theme: AppTheme) {
        self.theme = theme
        defaults.set(theme.rawValue, forKey: Self.themeKey)
    }

    private func applyLanguage(_ language: AppLanguage) {
        self.language = language
        languageCache.invalidate()
        defaults.set(language.rawValue, forKey: Self.languageKey)
        if language == .system {
            defaults.removeObject(forKey: "AppleLanguages")
        } else {
            defaults.set([language.rawValue], forKey: "AppleLanguages")
        }
    }

    private func applyDarkPages(_ on: Bool) {
        darkPages = on
        defaults.set(on, forKey: Self.darkPagesKey)
    }

    // MARK: Synced settings

    /// Uses the library's synced settings from now on: takes the values
    /// that are there and fills in the ones that are missing from this device.
    func attach(_ backend: SyncBackend) {
        synced = backend
        pullSynced()
        if backend.setting(SyncedSetting.theme) == nil { push(SyncedSetting.theme, SyncedSetting.encode(theme.rawValue)) }
        if backend.setting(SyncedSetting.language) == nil { push(SyncedSetting.language, SyncedSetting.encode(language.rawValue)) }
        if backend.setting(SyncedSetting.darkPages) == nil { push(SyncedSetting.darkPages, SyncedSetting.encode(darkPages)) }
        if backend.setting(SyncedSetting.eyeComfort) == nil, eyeComfort != EyeComfortValue() {
            push(SyncedSetting.eyeComfort, DisplayRules.eyeComfortJSON(eyeComfort))
        }
        if backend.setting(SyncedSetting.startup) == nil, startup != .lastNotebook {
            push(SyncedSetting.startup, SyncedSetting.encode(startup.rawValue))
        }
        for (key, fallback) in Self.flagDefaults where backend.setting(key) == nil && flag(key) != fallback {
            push(key, SyncedSetting.encode(flag(key)))
        }
        if backend.setting(SyncedSetting.textScale) == nil, textScale != TextScale.default {
            push(SyncedSetting.textScale, String(textScale))
        }
        if backend.setting(SyncedSetting.tapTimeout) == nil, tapTimeout != .normal {
            push(SyncedSetting.tapTimeout, String(tapTimeout.ms))
        }
        if backend.setting(SyncedSetting.studyReminder) == nil, studyReminder != nil {
            push(SyncedSetting.studyReminder, SyncedSetting.encode(StudyReminderTime.encode(studyReminder)))
        }
    }

    func detach() {
        synced = nil
    }

    /// Applies the synced values; called when another device changed them.
    func pullSynced() {
        guard let synced else { return }
        if let value = SyncedSetting.string(synced.setting(SyncedSetting.theme)), let theme = AppTheme(rawValue: value), theme != self.theme {
            applyTheme(theme)
        }
        if let value = SyncedSetting.string(synced.setting(SyncedSetting.language)), let language = AppLanguage(rawValue: value),
           language != self.language {
            applyLanguage(language)
        }
        if let value = SyncedSetting.bool(synced.setting(SyncedSetting.darkPages)), value != darkPages {
            applyDarkPages(value)
        }
        if let json = synced.setting(SyncedSetting.eyeComfort) {
            let value = DisplayRules.parseEyeComfort(json)
            if value != eyeComfort { applyEyeComfort(value) }
        }
        if let value = SyncedSetting.string(synced.setting(SyncedSetting.startup)), let choice = StartupChoice(rawValue: value),
           choice != startup {
            startup = choice
            defaults.set(choice.rawValue, forKey: SyncedSetting.startup)
        }
        for key in Self.flagDefaults.keys {
            if let value = SyncedSetting.bool(synced.setting(key)), value != flag(key) { applyFlag(key, value) }
        }
        if let value = SyncedSetting.int(synced.setting(SyncedSetting.textScale)), TextScale.clean(value) != textScale {
            applyTextScale(value)
        }
        if let value = SyncedSetting.int(synced.setting(SyncedSetting.tapTimeout)), TapTimeout.from(ms: value) != tapTimeout {
            applyTapTimeout(TapTimeout.from(ms: value))
        }
        if let json = synced.setting(SyncedSetting.studyReminder) {
            let time = StudyReminderTime.decode(SyncedSetting.string(json))
            if time != studyReminder {
                applyStudyReminder(time)
                // Another device changed it: plan it here without asking.
                Task { await StudyReminder.apply(time) }
            }
        }
    }

    private func push(_ key: String, _ value: String) {
        try? synced?.setSetting(key, value: value)
    }

    var languageCode: String { languageEntry.code }

    /// The locale for the chosen language with the device's region, or nil
    /// when the app follows the system.
    var localeOverride: Locale? {
        guard language != .system else { return nil }
        return languageEntry.locale
    }

    var isRightToLeft: Bool { languageCode == "ar" }

    var layoutDirectionOverride: LayoutDirection? {
        guard language != .system else { return nil }
        return isRightToLeft ? .rightToLeft : .leftToRight
    }

    /// The bundle with the strings of the language in use. Every L10n.tr asks for it, thousands of times a render, so
    /// it is made once per language (the .lproj lookup and, for System, the preferred-language match) and kept.
    var stringsBundle: Bundle { languageEntry.bundle }

    /// The chosen language's code, bundle and locale, from the cache.
    private var languageEntry: LanguageCache.Entry {
        languageCache.entry(for: language, make: Self.makeLanguageEntry)
    }

    static func makeLanguageEntry(_ language: AppLanguage) -> LanguageCache.Entry {
        let code = language.resolvedCode
        let locale = language == .system
            ? Locale.current
            : Locale(languageCode: Locale.LanguageCode(language.rawValue), languageRegion: Locale.current.region)
        return LanguageCache.Entry(language: language, code: code, bundle: stringsBundle(code: code), locale: locale)
    }

    static func stringsBundle(code: String) -> Bundle {
        if let path = Bundle.main.path(forResource: code, ofType: "lproj"), let bundle = Bundle(path: path) {
            return bundle
        }
        return .main
    }

    var locale: Locale { languageEntry.locale }
}

/// What one language needs on every string: its code, strings bundle and locale, kept until the language or the
/// system locale changes. Read from any thread (L10n runs off the main actor too), so the check and the swap happen
/// under a lock.
final class LanguageCache: @unchecked Sendable {
    struct Entry {
        let language: AppLanguage
        /// "en", "nl" or "ar"; for System, the device's best match (`AppLanguage.resolvedCode`).
        let code: String
        let bundle: Bundle
        /// The chosen language with the device's region; System's own locale for System.
        let locale: Locale
    }

    private let lock = NSLock()
    private var cached: Entry?

    func entry(for language: AppLanguage, make: (AppLanguage) -> Entry) -> Entry {
        lock.lock()
        defer { lock.unlock() }
        if let cached, cached.language == language { return cached }
        let entry = make(language)
        cached = entry
        return entry
    }

    /// The language changed, or the device's languages or region did (System follows them).
    func invalidate() {
        lock.lock()
        cached = nil
        lock.unlock()
    }

    /// Tests: the language whose entry is kept, nil when none is.
    var cachedLanguage: AppLanguage? {
        lock.lock()
        defer { lock.unlock() }
        return cached?.language
    }
}

/// The synced setting keys this app reads and writes, shared with the
/// Android and HarmonyOS apps (SYN-10). Values are JSON text.
enum SyncedSetting {
    /// "system", "light" or "dark".
    static let theme = "theme"
    /// "system", "en", "nl" or "ar".
    static let language = "language"
    /// true or false.
    static let darkPages = "darkPages"
    /// The core's eye comfort JSON (M9).
    static let eyeComfort = DisplayRules.eyeComfortKey
    // Flow 8, named as in docs/spec where the spec names them.
    /// "lastNotebook", "library" or "newNote".
    static let startup = "ui.startup"
    /// true or false (UI-01 `ui.resumeLastNote`).
    static let resume = "ui.resumeLastNote"
    /// true or false; on top of the system's Reduce Motion.
    static let reduceMotion = "a11y.reduceMotion"
    /// true or false: Reduce motion Off, over the system's (flow 8).
    static let reduceMotionOff = "a11y.reduceMotionOff"
    /// true or false: highlight colors with a shape each (UI-22).
    static let colorBlindMarks = "a11y.colorBlindMarks"
    /// true or false: VoiceOver reads recognized handwriting (UI-20).
    static let readHandwriting = "a11y.readHandwriting"
    /// true or false (PEN-05 `gestures.*`).
    static let twoFingerTap = "gestures.twoFingerTap"
    static let threeFingerTap = "gestures.threeFingerTap"
    /// true or false.
    static let showStreak = "study.showStreak"
    /// true or false (UI-20 `a11y.announceToolChanges`).
    static let announceToolChanges = "a11y.announceToolChanges"
    /// true or false: "New content from <device>" (UI-20).
    static let announceRemoteChanges = "a11y.announceRemoteChanges"

    static func encode(_ value: String) -> String {
        guard let data = try? JSONEncoder().encode(value) else { return "\"\"" }
        return String(decoding: data, as: UTF8.self)
    }

    static func encode(_ value: Bool) -> String {
        value ? "true" : "false"
    }

    /// A JSON string value; a bare word is taken as it is.
    static func string(_ json: String?) -> String? {
        guard let json else { return nil }
        if let data = json.data(using: .utf8), let value = try? JSONDecoder().decode(String.self, from: data) {
            return value
        }
        let trimmed = json.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func bool(_ json: String?) -> Bool? {
        switch json?.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "true": true
        case "false": false
        default: nil
        }
    }
}

/// The keys of the Lumen redesign's flags (LumenFlags.swift), one per area. They stay on this device and never sync:
/// a tester turns an area on for one iPad, not for every device of theirs. LumenFlags reads them from what the app
/// saved, never from a launch argument.
enum LumenFlagKey {
    static let shell = "lumen.shell"
    static let firstRun = "lumen.firstRun"
    static let library = "lumen.library"
    static let today = "lumen.today"
    static let search = "lumen.search"
    static let markdown = "lumen.markdown"
    static let settings = "lumen.settings"
    static let notebook = "lumen.notebook"
    static let pdf = "lumen.pdf"
    static let sync = "lumen.sync"
    static let share = "lumen.share"
    static let tasks = "lumen.tasks"
    static let study = "lumen.study"
    static let scan = "lumen.scan"
    static let knowledge = "lumen.knowledge"
    static let math = "lumen.math"
    static let ai = "lumen.ai"
    static let whiteboard = "lumen.whiteboard"
    static let importer = "lumen.import"
    static let slides = "lumen.slides"
    static let epub = "lumen.epub"
    static let voice = "lumen.voice"
    static let extras = "lumen.extras"
    static let extraPlaces = "lumen.extraPlaces"
}

/// Localized strings for code that needs a `String` rather than a `Text`
/// (toasts, accessibility labels, UIKit). Follows the in-app language.
enum L10n {
    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, bundle: settings.stringsBundle, locale: settings.locale)
    }

    /// A whole number in the in-app language's digits ("٢١" in Arabic), so
    /// numbers built outside a localized string match the ones inside.
    static func number(_ value: Int) -> String {
        value.formatted(.number.grouping(.never).locale(AppSettings.shared.locale))
    }

    /// A color name from the ink palette ("Blue", "Light blue").
    static func color(_ name: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: name, value: name, table: nil)
    }
}

extension UserDefaults {
    /// A yes/no setting, or `fallback` when it was never set. Unlike `object(forKey:) as? Bool`, this reads a
    /// launch argument too: `-library.aiCard NO` arrives as the string "NO", which `bool(forKey:)` understands.
    func flag(_ key: String, default fallback: Bool) -> Bool {
        object(forKey: key) == nil ? fallback : bool(forKey: key)
    }
}
