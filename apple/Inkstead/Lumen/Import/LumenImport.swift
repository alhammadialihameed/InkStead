// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Lumen look of Import (board gen/places/import.js), behind `LumenFlags.importer`. Presentation only: the apps
// are the ones Import has (`ImportApp`), picked through the same closure, and the files go through the same importers.

/// The Lumen import screens' own strings, in Lumen/Import/LumenImport.xcstrings (en, nl, ar), in the in-app language.
enum LumenImportStrings {
    static let table = "LumenImport"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

enum LumenImport {
    /// Whether Import draws its Lumen look (`LumenFlags.importer`, off by default).
    @MainActor static var isOn: Bool { LumenFlags.shared.importer }

    /// An app's symbol on its tile (board `SRC`).
    static func symbol(_ app: ImportApp) -> String {
        switch app {
        // A neutral pen over a line (board "GoodNotes and Notability", a pencil); never a third-party logo.
        case .goodnotes, .notability: "pencil.line"
        case .onenote: "book.closed"
        case .noteful, .starnote: "doc.richtext"
        case .obsidian, .niman: "doc.text"
        case .evernote: "archivebox"
        case .other: "folder"
        }
    }
}

extension LumenImport {
    /// A group's title. "Text and Markdown" comes from this area's own table, so Arabic keeps a space between "و" and
    /// the Latin word and the line does not break apart in bidi ("النصوص و Markdown").
    static func groupTitle(_ group: ImportAppGroup) -> String {
        group == .text ? LumenImportStrings.tr("Text and Markdown") : group.title
    }
}

/// The banner's picture in Lumen: three source tiles side by side, whole (no clipped stack), an arrow, then the
/// Lumen Arch tile. Decoration: the words beside it say what Import does.
struct LumenImportBannerArt: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                ForEach([ImportApp.goodnotes, .onenote, .obsidian], id: \.self) { app in
                    Image(systemName: LumenImport.symbol(app))
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(LumenImportArt.symbol)
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(LumenImportArt.tile(app)))
                }
            }
            Image(systemName: "arrow.forward")
                .font(.body.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
            LumenBrandTile(side: 48, radius: 13)
        }
        .dynamicTypeSize(.large)
        .accessibilityHidden(true)
    }
}

/// A sheet's navigation bar on a solid surface, so the scrolled list never shows through the title. Glass is for
/// controls, not for a header over content.
struct LumenSolidSheetHeader: ViewModifier {
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        content
            .toolbarBackground(colors.surfaceRaised, for: .navigationBar)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
    }
}

/// The fixed colours of the Import board's source tiles (category colours with a white symbol, the same in every
/// theme), by the board's own source.
enum LumenImportArt {
    // ink-content-begin: the Import board's source tiles, category colours that are the same in every theme
    static let symbol = Color(hex: 0xFFFFFF)

    static func tile(_ app: ImportApp) -> Color {
        switch app {
        case .goodnotes, .notability: Color(hex: 0x1F5EFF)
        case .onenote: Color(hex: 0x8E4EC6)
        case .noteful, .starnote: Color(hex: 0xE5484D)
        case .obsidian, .niman: Color(hex: 0x6E56CF)
        case .evernote: Color(hex: 0x30A46C)
        case .other: Color(hex: 0x8B8D98)
        }
    }
    // ink-content-end
}

/// An app as a source card (board `cards`): its symbol on its colour (44, radius 13), the name and what comes over.
/// On a wide sheet the card stands (tile above the words, three across); otherwise a row with a chevron. Flat with a
/// hairline, radius 22.
struct LumenImportSourceCard: View {
    let app: ImportApp
    let standing: Bool

    @Environment(\.inkColors) private var colors

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let layout = standing ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                              : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
        layout {
            Image(systemName: LumenImport.symbol(app))
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(LumenImportArt.symbol)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(LumenImportArt.tile(app)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: app.name)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                Text(verbatim: app.what)
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !standing {
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
            }
        }
        .padding(standing ? 16 : 14)
        .frame(maxWidth: .infinity, minHeight: standing ? 132 : 68, alignment: .topLeading)
        .background(colors.surfaceRaised, in: shape)
        .overlay(shape.strokeBorder(colors.outline, lineWidth: 1))
        .contentShape(shape)
    }
}
