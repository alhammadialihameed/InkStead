// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// App-side types for folder colors and symbols, notebook covers and pinned
// items (M9). The core stores them in the library's manifest and syncs
// them; the app maps the names to its own colors and SF Symbols. Only
// CoreAdapter+Looks.swift talks to the generated types.

/// A folder color, by the core's palette name.
enum FolderColor: String, CaseIterable, Identifiable {
    case red, orange, yellow, green, teal, blue, purple, pink, brown, gray

    var id: String { rawValue }

    /// Light and dark values from the shared M9 spec.
    private var values: (light: UInt32, dark: UInt32) {
        switch self {
        case .red: (0xD62828, 0xF06A6A)
        case .orange: (0xE8740F, 0xF59A4A)
        case .yellow: (0xD9A300, 0xF2C94C)
        case .green: (0x2A9D4B, 0x5CC27A)
        case .teal: (0x14968C, 0x4CC4BA)
        case .blue: (0x1F5FBF, 0x6A9BEF)
        case .purple: (0x7B3FB8, 0xA97AE0)
        case .pink: (0xD94690, 0xEE85BA)
        case .brown: (0x8A5A2B, 0xC08A5A)
        case .gray: (0x6B6B6B, 0xA0A0A0)
        }
    }

    /// Follows light and dark mode.
    var color: Color {
        let (light, dark) = values
        return Color(UIColor { traits in
            UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    var title: String {
        switch self {
        case .red: LK.tr("Red")
        case .orange: LK.tr("Orange")
        case .yellow: LK.tr("Yellow")
        case .green: LK.tr("Green")
        case .teal: LK.tr("Teal")
        case .blue: LK.tr("Blue")
        case .purple: LK.tr("Purple")
        case .pink: LK.tr("Pink")
        case .brown: LK.tr("Brown")
        case .gray: LK.tr("Gray")
        }
    }
}

/// A folder symbol, by the core's name.
enum FolderSymbol: String, CaseIterable, Identifiable {
    case star, heart, book, briefcase, school, science, lightbulb, music, home, globe, calendar, pencil

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .star: "star.fill"
        case .heart: "heart.fill"
        case .book: "book.fill"
        case .briefcase: "briefcase.fill"
        case .school: "graduationcap.fill"
        case .science: "flask.fill"
        case .lightbulb: "lightbulb.fill"
        case .music: "music.note"
        case .home: "house.fill"
        case .globe: "globe"
        case .calendar: "calendar"
        case .pencil: "pencil"
        }
    }

    var title: String {
        switch self {
        case .star: LK.tr("Star")
        case .heart: LK.tr("Heart")
        case .book: LK.tr("Book")
        case .briefcase: LK.tr("Briefcase")
        case .school: LK.tr("School")
        case .science: LK.tr("Science")
        case .lightbulb: LK.tr("Light bulb")
        case .music: LK.tr("Music")
        case .home: LK.tr("Home")
        case .globe: LK.tr("Globe")
        case .calendar: LK.tr("Calendar")
        case .pencil: LK.tr("Pencil")
        }
    }
}

/// A notebook cover as the core stores it.
enum NotebookCover: Equatable {
    case firstPage
    case builtin(String)
    case image(String)

    static let pageValue = "page"

    init?(_ value: String?) {
        guard let value else { return nil }
        if value == Self.pageValue {
            self = .firstPage
        } else if value.hasPrefix("builtin:") {
            self = .builtin(String(value.dropFirst("builtin:".count)))
        } else if value.hasPrefix("image:") {
            self = .image(String(value.dropFirst("image:".count)))
        } else {
            return nil
        }
    }
}

/// One built-in cover from the core.
struct BuiltinCoverInfo: Identifiable, Hashable {
    /// The core's covers, for their color before the picture is drawn and
    /// for the stub.
    static let known: [BuiltinCoverInfo] = [
        ("navy-linen", "Navy linen", "#1F3A5F"), ("forest-linen", "Forest linen", "#2F5D46"),
        ("coral-dots", "Coral dots", "#E06A55"), ("sand-dots", "Sand dots", "#D8C3A0"),
        ("ocean-stripes", "Ocean stripes", "#2A6FA8"), ("plum-stripes", "Plum stripes", "#6B3F69"),
        ("slate-grid", "Slate grid", "#4A5560"), ("teal-waves", "Teal waves", "#2C8C88"),
        ("amber-sun", "Amber sun", "#E3A33B"), ("mint-blocks", "Mint blocks", "#8CC7AE"),
        ("ink-marble", "Ink marble", "#22252B"), ("kraft", "Kraft", "#B88A5A"),
    ].map { BuiltinCoverInfo(id: $0.0, name: $0.1, color: $0.2) }

    let id: String
    /// English, from the core; `title` translates it.
    let name: String
    /// `#RRGGBB`.
    let color: String

    var title: String {
        switch id {
        case "navy-linen": LK.tr("Navy linen")
        case "forest-linen": LK.tr("Forest linen")
        case "coral-dots": LK.tr("Coral dots")
        case "sand-dots": LK.tr("Sand dots")
        case "ocean-stripes": LK.tr("Ocean stripes")
        case "plum-stripes": LK.tr("Plum stripes")
        case "slate-grid": LK.tr("Slate grid")
        case "teal-waves": LK.tr("Teal waves")
        case "amber-sun": LK.tr("Amber sun")
        case "mint-blocks": LK.tr("Mint blocks")
        case "ink-marble": LK.tr("Ink marble")
        case "kraft": LK.tr("Kraft")
        default: name
        }
    }

    var swatch: Color {
        let hex = color.hasPrefix("#") ? String(color.dropFirst()) : color
        return Color(UIColor(rgb: UInt32(hex, radix: 16) ?? 0x808080))
    }
}

extension LibraryEntry {
    var folderColor: FolderColor? { color.flatMap(FolderColor.init(rawValue:)) }
    var folderSymbol: FolderSymbol? { symbol.flatMap(FolderSymbol.init(rawValue:)) }
    var notebookCover: NotebookCover? { NotebookCover(cover) }
}

extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

/// Folder colors and symbols, covers and pins of the open library. Every
/// call may run off the main thread.
protocol LooksBackend: AnyObject {
    func setFolderColor(_ path: String, color: String?) throws -> LibraryEntry
    func setFolderSymbol(_ path: String, symbol: String?) throws -> LibraryEntry
    func setPinned(_ path: String, pinned: Bool) throws -> LibraryEntry
    /// In the order they were pinned.
    func pinnedItems() throws -> [LibraryEntry]
    /// `page`, `builtin:<id>`, or nil for the default.
    func setNotebookCover(_ path: String, cover: String?) throws -> LibraryEntry
    /// A JPEG, PNG or WebP picture.
    func setNotebookCoverImage(_ path: String, data: Data, ext: String) throws -> LibraryEntry
    /// The cover to draw, `widthPx` wide for drawn covers; nil for the
    /// default cover or an encrypted notebook.
    func notebookCover(_ path: String, widthPx: Int) -> Data?
    func builtinCovers() -> [BuiltinCoverInfo]
    func builtinCoverPNG(_ id: String, widthPx: Int) -> Data?
}

/// Strings of this feature, in Looks.xcstrings.
enum LK {
    static let table = "Looks"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}
