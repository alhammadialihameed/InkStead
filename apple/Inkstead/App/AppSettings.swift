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

/// App-wide settings kept on this device: theme and language. Changes apply
/// at once; the language is also handed to the system for the next launch,
/// so system menus and alerts follow it too.
@Observable
final class AppSettings {
    static let shared = AppSettings()

    private static let themeKey = "ui.theme"
    private static let languageKey = "ui.language"

    private let defaults: UserDefaults
    private(set) var theme: AppTheme
    private(set) var language: AppLanguage

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        theme = AppTheme(rawValue: defaults.string(forKey: Self.themeKey) ?? "") ?? .system
        // A launch argument such as `-ui.language ar` lands in the defaults too,
        // which the UI tests use for the Arabic screenshots.
        language = AppLanguage(rawValue: defaults.string(forKey: Self.languageKey) ?? "") ?? .system
    }

    func setTheme(_ theme: AppTheme) {
        self.theme = theme
        defaults.set(theme.rawValue, forKey: Self.themeKey)
    }

    func setLanguage(_ language: AppLanguage) {
        self.language = language
        defaults.set(language.rawValue, forKey: Self.languageKey)
        if language == .system {
            defaults.removeObject(forKey: "AppleLanguages")
        } else {
            defaults.set([language.rawValue], forKey: "AppleLanguages")
        }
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

/// Localized strings for code that needs a `String` rather than a `Text`
/// (toasts, accessibility labels, UIKit). Follows the in-app language.
enum L10n {
    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, bundle: settings.stringsBundle, locale: settings.locale)
    }

    /// A color name from the ink palette ("Blue", "Light blue").
    static func color(_ name: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: name, value: name, table: nil)
    }
}
