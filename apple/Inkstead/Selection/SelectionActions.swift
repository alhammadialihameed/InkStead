// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

#if canImport(Translation)
import Translation
#endif

// Look up, translate and search the web from a selection (UI-28) on iPad and
// iPhone. The core decides what the menu offers (`selectionTools`); this is
// the system side: the dictionary (`UIReferenceLibraryViewController`), the
// Translation framework on the device (shown with `translationPresentation`
// by the card in Phase 4), and the default browser's search
// (`x-web-search://`, which uses the person's own search engine).
//
// Privacy: look up and translation run on the device; "Search the web"
// hands the text to the person's browser, after asking in an encrypted note.

enum SelectionActions {
    /// The system dictionary has an entry for `term`.
    static func canLookUp(_ term: String) -> Bool {
        UIReferenceLibraryViewController.dictionaryHasDefinition(forTerm: term)
    }

    /// The system dictionary for `term`, to present as a sheet or popover.
    static func dictionary(for term: String) -> UIViewController {
        UIReferenceLibraryViewController(term: term)
    }

    /// The search of the default browser and search engine.
    static func webSearchURL(_ text: String) -> URL? {
        // `x-web-search://?<query>` takes the query as the whole query string. A query string reads
        // `+` as a space and `&`, `=`, `#` as its own: those are encoded too, so "C++" stays "C++".
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "+&=#?")
        guard let encoded = text.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return URL(string: "x-web-search://?" + encoded)
    }

    /// Opens the search; `false` when the system could not.
    @MainActor
    static func searchWeb(_ text: String) async -> Bool {
        guard let url = webSearchURL(text) else { return false }
        return await UIApplication.shared.open(url)
    }

    /// Whether the device can translate from `source` (empty: detect) to
    /// `target` on the device now, or after downloading the languages
    /// (the system asks).
    static func canTranslate(from source: String, to target: String) async -> Bool {
        #if canImport(Translation)
        let availability = LanguageAvailability()
        let to = Locale.Language(identifier: target)
        if source.isEmpty {
            let languages = await availability.supportedLanguages
            return languages.contains { $0.minimalIdentifier == to.minimalIdentifier }
        }
        let status = await availability.status(from: Locale.Language(identifier: source), to: to)
        return status != .unsupported
        #else
        return false
        #endif
    }
}
