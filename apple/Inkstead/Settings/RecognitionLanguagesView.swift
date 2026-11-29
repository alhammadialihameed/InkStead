// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Settings › PDF and ePub › Recognition languages (flow 8 `set-ocr-languages`, the owner's kept rows): the languages
/// text in scans and photos is recognized in, on this device. Several at once; at least one stays chosen. The scan
/// sheet's "Automatic" reads in these.
enum RecognitionLanguages {
    static let key = "scan.recognitionLanguages"

    /// The languages offered, in the design's order, with the tag the recognizer takes.
    static let offered: [(code: String, tag: String)] = [
        ("en", "en-US"), ("ar", "ar-SA"), ("nl", "nl-NL"), ("de", "de-DE"), ("fr", "fr-FR"),
    ]

    /// The chosen language codes; until something is chosen, the app's language and English, as before.
    static func chosen(_ defaults: UserDefaults = .standard) -> [String] {
        let codes = offered.map(\.code)
        if let stored = defaults.stringArray(forKey: key)?.filter(codes.contains), !stored.isEmpty { return stored }
        let app = AppSettings.shared.languageCode
        return (codes.contains(app) && app != "en" ? [app] : []) + ["en"]
    }

    static func set(_ codes: [String], _ defaults: UserDefaults = .standard) {
        let kept = offered.map(\.code).filter(codes.contains)
        guard !kept.isEmpty else { return }
        defaults.set(kept, forKey: key)
    }

    /// The recognizer's tags for the chosen languages, the app's language first.
    static func tags(_ defaults: UserDefaults = .standard) -> [String] {
        let chosen = chosen(defaults)
        let app = AppSettings.shared.languageCode
        let ordered = chosen.filter { $0 == app } + chosen.filter { $0 != app }
        return ordered.compactMap { code in offered.first { $0.code == code }?.tag }
    }

    /// "Arabic", in the app's language.
    static func name(_ code: String) -> String {
        let locale = AppSettings.shared.locale
        return locale.localizedString(forLanguageCode: code)?.capitalized(with: locale) ?? code
    }

    /// "English, Arabic": the chosen ones, in the order offered.
    static func summary(_ defaults: UserDefaults = .standard) -> String {
        let chosen = chosen(defaults)
        let names = offered.map(\.code).filter(chosen.contains).map(name)
        return ListFormatter.localizedString(byJoining: names)
    }
}

/// The page: one checkmark row per language.
struct RecognitionLanguagesView: View {
    @State private var chosen = RecognitionLanguages.chosen()

    var body: some View {
        List {
            Section {
                ForEach(RecognitionLanguages.offered, id: \.code) { language in
                    InkChoiceRow(isSelected: chosen.contains(language.code)) {
                        toggle(language.code)
                    } label: {
                        Text(verbatim: RecognitionLanguages.name(language.code))
                    }
                    .accessibilityIdentifier("settings.ocrLanguage.\(language.code)")
                }
            } header: {
                Text(kept: "Text in scans and photos is recognized in these languages, on this device.")
            } footer: {
                Text(kept: "More languages make recognition a little slower.")
            }
        }
        .navigationTitle(Text(kept: "Recognition languages"))
    }

    private func toggle(_ code: String) {
        var next = chosen
        if let index = next.firstIndex(of: code) {
            // At least one language stays chosen.
            guard next.count > 1 else { return }
            next.remove(at: index)
        } else {
            next.append(code)
        }
        RecognitionLanguages.set(next)
        chosen = RecognitionLanguages.chosen()
    }
}
