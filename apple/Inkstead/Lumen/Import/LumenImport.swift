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
    static func usesColumns(width: CGFloat, pad: Bool, accessibilitySize: Bool) -> Bool {
        pad && width >= 680 && !accessibilitySize
    }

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

    /// What an app's card says it brings. "Other files" from this table: the Arabic in the shared table starts with
    /// "PDF" and glues و to the Latin names (وePub, وMarkdown), so the line read left to right and broke apart; here it
    /// starts with a right-to-left mark and keeps a space after each و, as "النصوص و Markdown".
    static func what(_ app: ImportApp) -> String {
        app == .other ? LumenImportStrings.tr("PDF, ePub, images, Markdown, Apple Notes, Keep, Bear or Notion exports") : app.what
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

/// The fixed colours of the Import board's source tiles (category colours with a white symbol, the same in every
/// theme), by the board's own source.
enum LumenImportArt {
    static func history(_ source: String) -> (String, LumenTileHue) {
        switch source {
        case "folder": ("folder", .purple)
        case "archive", "encrypted_archive", "backup", "pack": ("archivebox", .navy)
        case "app_export": ("square.and.arrow.down", .green)
        case "notebook": ("pencil.line", .blue)
        case "onenote": ("book.closed", .purple)
        case "office": ("display", .cobalt)
        case "pdf-notebook", "pdf_export": ("doc.richtext", .red)
        case "recording", "spoken_recording": ("waveform", .orange)
        case "web_page": ("globe", .teal)
        default: ("doc", .gray)
        }
    }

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

/// The two notebook formats need different pickers and recording options.
enum LumenImportSource: Hashable {
    case appleNotes, notebooks, pdfs, archive, office, app(ImportApp)

    static let ordered: [Self] = [
        .appleNotes, .app(.onenote), .notebooks, .pdfs, .app(.obsidian), .app(.evernote),
        .archive, .office, .app(.other)
    ]
    static let additional: [Self] = [.app(.niman)]


    var routes: [ImportApp] {
        switch self {
        case .appleNotes, .archive, .office: [.other]
        case .pdfs: [.noteful, .starnote]
        case .notebooks: [.goodnotes, .notability]
        case .app(let app): [app]
        }
    }

    static func matching(_ query: String) -> [Self] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return ordered + additional }
        let matches = Set(ImportApp.groups(matching: needle).flatMap(\.apps))
        return (ordered + additional).filter { source in
            if source == .archive { return (LumenImportStrings.tr("Inkstead archive") + " zip age").localizedCaseInsensitiveContains(needle) }
            if source == .office { return (LumenImportStrings.tr("Word, PowerPoint and Excel") + " docx pptx xlsx").localizedCaseInsensitiveContains(needle) }
            if source == .appleNotes {
                return LumenImportStrings.tr("Apple Notes").localizedCaseInsensitiveContains(needle)
                    || "Apple Notes".localizedCaseInsensitiveContains(needle)
            }
            return !matches.isDisjoint(with: source.routes)
        }
    }
}

/// An app as a source card (board `cards`): its symbol on its colour (44, radius 13), the name and what comes over.
/// On a wide sheet the card stands (tile above the words, three across); otherwise a row with a chevron. Flat with a
/// hairline, radius 22.
struct LumenImportSourceCard: View {
    let app: ImportApp
    let standing: Bool
    var source: LumenImportSource?
    var selected = false
    var contrast = LumenControlContrast()

    private var title: String {
        switch source {
        case .appleNotes: LumenImportStrings.tr("Apple Notes")
        case .notebooks: LumenImportStrings.tr("Goodnotes and Notability")
        case .pdfs: LumenImportStrings.tr("Noteful, StarNote and other PDFs")
        case .archive: LumenImportStrings.tr("Inkstead archive")
        case .office: LumenImportStrings.tr("Word, PowerPoint and Excel")
        case .app(.obsidian): LumenImportStrings.tr("Obsidian or a Markdown folder")
        default: app.name
        }
    }

    @Environment(\.inkColors) private var colors

    private var art: (String, Color) {
        switch source {
        case .appleNotes: ("note.text", LumenTileHue.yellow.fill)
        case .archive: ("archivebox", LumenTileHue.navy.fill)
        case .office: ("display", LumenTileHue.cobalt.fill)
        default: (LumenImport.symbol(app), LumenImportArt.tile(app))
        }
    }

    private var detail: String {
        switch source {
        case .appleNotes: LumenImportStrings.tr("PDF, Markdown or HTML")
        case .archive: ".zip, .zip.age"
        case .office: ".docx, .pptx, .xlsx"
        case .pdfs: LumenImportStrings.tr("Exported PDF notebooks")
        default: LumenImport.what(app)
        }
    }

    private var icon: some View {
        Image(systemName: art.0).font(.system(size: 20, weight: .medium))
            .foregroundStyle(contrast.needsEdge ? colors.onSurface : LumenImportArt.symbol)
            .frame(width: 44, height: 44)
            .background(contrast.needsEdge ? colors.surfaceSunken : art.1, in: RoundedRectangle(cornerRadius: 13))
            .accessibilityHidden(true)
    }

    private var labels: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title).font(.callout.weight(.semibold)).foregroundStyle(colors.onSurface)
            Text(verbatim: detail).font(.footnote).foregroundStyle(colors.onSurfaceMuted)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let layout = standing ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                              : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
        layout {
            icon
            labels.frame(maxWidth: .infinity, alignment: .leading)
            if !standing {
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
            }
        }
        .padding(standing ? 16 : 14)
        .frame(maxWidth: .infinity, minHeight: standing ? 132 : 68, alignment: .topLeading)
        .inkSelected(selected, in: shape, unselectedFill: colors.surfaceRaised, selectedFill: colors.tintSoft, edgeWidth: contrast.edgeWidth)
        .overlay { if !selected && contrast.needsEdge { shape.strokeBorder(colors.outlineStrong, lineWidth: 1) } }
        .contentShape(shape)
    }
}
