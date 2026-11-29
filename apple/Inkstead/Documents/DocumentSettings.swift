// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Settings › PDF and ePub (flow 8 `set-documents`, the owner's kept rows): how new books start and how the PDF
/// reader behaves, on this device. Each reader still keeps what you choose in it (a book's own text size, the strip
/// you hide while reading).
enum DocumentSettings {
    static let newBookTextSizeKey = "epub.newBookFont"
    static let pageTurnKey = "pdf.pageTurn"
    static let showsStripKey = "pdf.showStrip"
    static let offersRecognizeKey = "scan.offerRecognize"
    static let twoFingerTapKey = "pdf.twoFingerTap"

    /// Text size for new books: 90, 100, 115 and 130 % (`pick-booktext`).
    static let newBookTextSizes: [Double] = [0.9, 1, 1.15, 1.3]

    /// A PDF scrolls on, or turns a page at a time.
    enum PageTurn: String, CaseIterable, Identifiable {
        case scroll, pages
        var id: String { rawValue }
        var title: String {
            switch self {
            case .scroll: KeptL10n.tr("Scroll")
            case .pages: KeptL10n.tr("Page by page")
            }
        }
    }

    /// What a two-finger tap does in the PDF reader (`pick-pdftap`).
    enum TwoFingerTap: String, CaseIterable, Identifiable {
        case nothing, undo, strip
        var id: String { rawValue }
        var title: String {
            switch self {
            case .nothing: L10n.tr("Nothing")
            case .undo: L10n.tr("Undo")
            case .strip: KeptL10n.tr("Show or hide the page strip")
            }
        }
    }

    /// The size a book starts at the first time it opens (100 % by default).
    static func newBookTextSize(_ defaults: UserDefaults = .standard) -> Double {
        defaults.object(forKey: newBookTextSizeKey) as? Double ?? 1
    }

    static func pageTurn(_ defaults: UserDefaults = .standard) -> PageTurn {
        defaults.string(forKey: pageTurnKey).flatMap(PageTurn.init(rawValue:)) ?? .scroll
    }

    /// The page strip shows when a PDF opens (on by default).
    static func showsStrip(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: showsStripKey) as? Bool ?? true
    }

    /// "This looks like a scan. Recognize text?" may ask (on by default).
    static func offersRecognize(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: offersRecognizeKey) as? Bool ?? true
    }

    static func twoFingerTap(_ defaults: UserDefaults = .standard) -> TwoFingerTap {
        defaults.string(forKey: twoFingerTapKey).flatMap(TwoFingerTap.init(rawValue:)) ?? .nothing
    }

    /// Restore PDF and ePub defaults: these go back with the group's others.
    static func restoreDefaults(_ defaults: UserDefaults = .standard) {
        for key in [newBookTextSizeKey, pageTurnKey, showsStripKey, offersRecognizeKey, twoFingerTapKey, RecognitionLanguages.key] {
            defaults.removeObject(forKey: key)
        }
    }
}
