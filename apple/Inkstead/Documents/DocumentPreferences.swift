// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

enum DocumentPreferences {
    static let bookTextKey = "documents.bookText"
    static let pageTurnKey = "documents.pageTurn"
    static let pageStripKey = "documents.showPages"
    static let offerOCRKey = "documents.offerOcr"
    static let twoFingerTapKey = "documents.twoFingerTap"

    static let bookTextSizes = [90, 100, 115, 130]
    static let defaultBookTextSize = 100
    static let defaultOfferOCR = true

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
