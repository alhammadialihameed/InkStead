// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import SwiftUI

/// Theme choice (UI-07). Paper comes in M9.
enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .system: "Match system"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// The forced scheme, or nil to follow the system.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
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
    private(set) var theme: AppTheme
    private(set) var language: AppLanguage
    /// Pages turn dark with the dark theme. Off: pages stay white.
    private(set) var darkPages: Bool
    /// Eye comfort (M9): a warm tint with less blue light, maybe on a schedule.
    private(set) var eyeComfort: EyeComfortValue

    /// The open library's synced settings, while one is attached.
    @ObservationIgnored private weak var synced: SyncBackend?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        theme = AppTheme(rawValue: defaults.string(forKey: Self.themeKey) ?? "") ?? .system
        // A launch argument such as `-ui.language ar` lands in the defaults too,
        // which the UI tests use for the Arabic screenshots.
        language = AppLanguage(rawValue: defaults.string(forKey: Self.languageKey) ?? "") ?? .system
        darkPages = defaults.object(forKey: Self.darkPagesKey) as? Bool ?? false
        eyeComfort = DisplayRules.parseEyeComfort(defaults.string(forKey: Self.eyeComfortKey))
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
    }

    private func push(_ key: String, _ value: String) {
        try? synced?.setSetting(key, value: value)
    }

    var languageCode: String { language.resolvedCode }

    /// The locale for the chosen language with the device's region, or nil
    /// when the app follows the system.
    var localeOverride: Locale? {
        guard language != .system else { return nil }
        return Locale(languageCode: Locale.LanguageCode(language.rawValue), languageRegion: Locale.current.region)
    }

    var isRightToLeft: Bool { languageCode == "ar" }

    var layoutDirectionOverride: LayoutDirection? {
        guard language != .system else { return nil }
        return isRightToLeft ? .rightToLeft : .leftToRight
    }

    /// The bundle with the strings of the language in use.
    var stringsBundle: Bundle {
        if let path = Bundle.main.path(forResource: languageCode, ofType: "lproj"), let bundle = Bundle(path: path) {
            return bundle
        }
        return .main
    }

    var locale: Locale { localeOverride ?? .current }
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
