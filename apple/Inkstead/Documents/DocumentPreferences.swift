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
    static let defaultPageStrip = false
    static let defaultOfferOCR = true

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
