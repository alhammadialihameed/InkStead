// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

enum DocumentPreferences {
    static let bookTextKey = "documents.bookText"
    static let pageTurnKey = "documents.pageTurn"
    static let pageStripKey = "documents.showPages"
    static let offerOCRKey = "documents.offerOcr"
    static let recognitionLanguagesKey = "documents.recognitionLanguages"
    static let twoFingerTapKey = "documents.twoFingerTap"

    static let bookTextSizes = [90, 100, 115, 130]
    static let defaultBookTextSize = 100
    static let defaultOfferOCR = true

    /// A language selectable for text recognition in scans and photos (flow 8 & flow 10).
    struct RecognitionLanguage: Identifiable, Hashable {
        let code: String
        let fallbackName: String

        var id: String { code }

        func title(in locale: Locale = AppSettings.shared.locale) -> String {
            let langCode = Locale(identifier: code).language.languageCode?.identifier ?? code
            if let localized = locale.localizedString(forLanguageCode: langCode), !localized.isEmpty {
                return localized.localizedCapitalized
            }
            return fallbackName
        }
    }

    /// Supported recognition languages offered in Settings and Scan save/OCR.
    static let availableRecognitionLanguages: [RecognitionLanguage] = [
        RecognitionLanguage(code: "en-US", fallbackName: "English"),
        RecognitionLanguage(code: "ar-SA", fallbackName: "Arabic"),
        RecognitionLanguage(code: "nl-NL", fallbackName: "Dutch"),
        RecognitionLanguage(code: "fr-FR", fallbackName: "French"),
        RecognitionLanguage(code: "de-DE", fallbackName: "German"),
        RecognitionLanguage(code: "es-ES", fallbackName: "Spanish"),
        RecognitionLanguage(code: "it-IT", fallbackName: "Italian"),
        RecognitionLanguage(code: "pt-BR", fallbackName: "Portuguese"),
        RecognitionLanguage(code: "zh-Hans", fallbackName: "Chinese"),
        RecognitionLanguage(code: "ja-JP", fallbackName: "Japanese"),
        RecognitionLanguage(code: "ko-KR", fallbackName: "Korean"),
    ]

    /// Default recognition languages: the app's language first, then English.
    static func defaultRecognitionLanguages(appLocale: Locale = AppSettings.shared.locale) -> [String] {
        let appLang = appLocale.language.languageCode?.identifier ?? "en"
        var result: [String] = []
        if let matched = availableRecognitionLanguages.first(where: {
            Locale(identifier: $0.code).language.languageCode?.identifier == appLang
        }) {
            result.append(matched.code)
        } else {
            result.append(appLocale.identifier(.bcp47))
        }
        if !result.contains("en-US") && appLang != "en" {
            result.append("en-US")
        }
        return result
    }

    /// Stored multi-select recognition languages, migrating from the legacy 3-way `scan.languages` key if needed.
    static func recognitionLanguages(in defaults: UserDefaults = .standard, appLocale: Locale = AppSettings.shared.locale) -> [String] {
        if let stored = defaults.stringArray(forKey: recognitionLanguagesKey) {
            let cleaned = normalizedRecognitionLanguages(stored)
            if !cleaned.isEmpty { return cleaned }
        }
        if let legacy = defaults.string(forKey: "scan.languages") {
            switch legacy {
            case "english": return ["en-US"]
            case "englishArabic": return ["en-US", "ar-SA"]
            default: break
            }
        }
        return defaultRecognitionLanguages(appLocale: appLocale)
    }

    static func setRecognitionLanguages(_ tags: [String], in defaults: UserDefaults = .standard, appLocale: Locale = AppSettings.shared.locale) {
        let cleaned = normalizedRecognitionLanguages(tags)
        defaults.set(cleaned.isEmpty ? defaultRecognitionLanguages(appLocale: appLocale) : cleaned, forKey: recognitionLanguagesKey)
    }

    /// Toggles `code` while keeping at least one language selected.
    static func toggledRecognitionLanguage(_ code: String, in current: [String]) -> [String] {
        var next = normalizedRecognitionLanguages(current)
        if let index = next.firstIndex(of: code) {
            guard next.count > 1 else { return next }
            next.remove(at: index)
            return next
        }
        next.append(code)
        let order = availableRecognitionLanguages.map(\.code)
        return next.sorted { lhs, rhs in
            let l = order.firstIndex(of: lhs) ?? order.count
            let r = order.firstIndex(of: rhs) ?? order.count
            return l < r
        }
    }

    /// Human-readable summary for the Languages pill, e.g. "English, Arabic".
    static func recognitionLanguagesSummary(_ tags: [String], locale: Locale = AppSettings.shared.locale) -> String {
        let cleaned = normalizedRecognitionLanguages(tags)
        let names = cleaned.map { code -> String in
            if let entry = availableRecognitionLanguages.first(where: { $0.code == code }) {
                return entry.title(in: locale)
            }
            let langCode = Locale(identifier: code).language.languageCode?.identifier ?? code
            return locale.localizedString(forLanguageCode: langCode)?.localizedCapitalized ?? code
        }
        return names.joined(separator: ", ")
    }

    private static func normalizedRecognitionLanguages(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for tag in tags {
            let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            result.append(trimmed)
        }
        return result
    }

    /// Wide layouts show the strip by default; narrow layouts keep it closed until asked.
    static func defaultPageStrip(isNarrow: Bool) -> Bool { !isNarrow }

    static func pageStripDefault(stored: Bool?, isNarrow: Bool) -> Bool {
        stored ?? defaultPageStrip(isNarrow: isNarrow)
    }

    static func pageStripDefault(isNarrow: Bool, in defaults: UserDefaults) -> Bool {
        let stored = defaults.object(forKey: pageStripKey) != nil ? defaults.bool(forKey: pageStripKey) : nil
        return pageStripDefault(stored: stored, isNarrow: isNarrow)
    }

    enum PageTurn: String {
        case scroll, pages

        static let defaultValue = Self.scroll
    }

    enum TwoFingerTap: String {
        case nothing, undo, pages

        static let defaultValue = Self.undo

        @MainActor
        func perform(undo: () -> Void, toggleStrip: () -> Void) {
            switch self {
            case .nothing: break
            case .undo: undo()
            case .pages: toggleStrip()
            }
        }
    }

    static func bookFontScale(in defaults: UserDefaults) -> Double {
        let size = defaults.integer(forKey: bookTextKey)
        return Double(bookTextSizes.contains(size) ? size : defaultBookTextSize) / 100
    }
}

/// The open reader can hide or reveal its strip without changing the next reader's default.
struct PDFPageStripVisibility {
    private var choice: Bool?

    func isEnabled(default defaultValue: Bool) -> Bool { choice ?? defaultValue }

    mutating func setEnabled(_ enabled: Bool) { choice = enabled }
}
