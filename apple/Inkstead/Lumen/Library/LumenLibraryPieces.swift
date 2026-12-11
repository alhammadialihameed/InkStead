// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The pieces around the Lumen library's tiles (board places/library): the kind filter chips, the headings, and the
// strings of the area. Only presentation: what a screen lists, and how it is sorted, stays the screen's own.

/// The kinds the library's filter chips offer. A chip shows only when a kind is there; All always shows.
enum LumenKind: String, CaseIterable, Identifiable, Sendable {
    case all, notebooks, notes, pdfs, books, files

    var id: String { rawValue }

    /// The kind of `entry` for the chips; nil for a folder, which the chips leave alone.
    static func of(_ entry: LibraryEntry) -> LumenKind? {
        switch entry.kind {
        case .folder: return nil
        case .notebook: return .notebooks
        case .note: return .notes
        case .file:
            switch entry.fileExtension.lowercased() {
            case "pdf": return .pdfs
            case "epub": return .books
            default: return .files
            }
        }
    }

    /// Whether `entry` shows under this chip. Folders always do.
    func matches(_ entry: LibraryEntry) -> Bool {
        guard self != .all, let kind = Self.of(entry) else { return true }
        return kind == self
    }

    /// The chips for `entries`: All, then each kind that is there, in the board's order.
    static func chips(for entries: [LibraryEntry]) -> [LumenKind] {
        let present = Set(entries.compactMap(of))
        return [.all] + allCases.filter { $0 != .all && present.contains($0) }
    }

    var title: String {
        switch self {
        case .all: LumenLibraryStrings.tr("All")
        case .notebooks: LumenLibraryStrings.tr("Notebooks")
        case .notes: LumenLibraryStrings.tr("Notes")
        case .pdfs: LumenLibraryStrings.tr("PDFs")
        case .books: LumenLibraryStrings.tr("Books")
        case .files: LumenLibraryStrings.tr("Other files")
        }
    }
}

/// "Show only": one chip per kind that is there, one on at a time. Nothing with a single kind (All says it all).
struct LumenKindChips: View {
    let entries: [LibraryEntry]
    @Binding var kind: LumenKind

    var body: some View {
        let chips = LumenKind.chips(for: entries)
        if chips.count > 2 || kind != .all {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Spacing.s2) {
                    ForEach(chips) { chip in
                        InkChip(Text(verbatim: chip.title), isOn: Binding(
                            get: { kind == chip },
                            set: { on in withLumenAnimation(Tokens.Motion.fade) { kind = on ? chip : .all } }
                        ))
                        .accessibilityIdentifier("library.kind.\(chip.rawValue)")
                    }
                }
            }
            // Kept inside its own frame: a chip that scrolls never runs under the order beside the row.
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: LumenLibraryStrings.tr("Show only")))
            .accessibilityIdentifier("library.kinds")
        }
    }
}

/// "Nothing of this kind": the chips left nothing, with the way back to everything.
struct LumenNothingOfKind: View {
    let onShowAll: () -> Void

    var body: some View {
        InkEmptyState(
            systemImage: "line.3.horizontal.decrease.circle",
            title: Text(verbatim: LumenLibraryStrings.tr("Nothing of this kind")),
            message: Text(verbatim: LumenLibraryStrings.tr("Nothing here is of this kind yet.")),
            primary: .init(label: Text(verbatim: LumenLibraryStrings.tr("Show everything")),
                           identifier: "library.kinds.showAll", perform: onShowAll)
        )
        .frame(maxWidth: .infinity)
        .padding(.vertical, Tokens.Spacing.s8)
        .accessibilityIdentifier("library.noKind")
    }
}

/// A section's heading: bold 20, with what belongs to it at the trailing end ("Recent  Clear Recent").
struct LumenSectionHeading<Trailing: View>: View {
    let title: Text
    var count: Int?
    /// The heading's own identifier, on the title alone so the trailing control keeps its own.
    var identifier: String?
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s1))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3))
        layout {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
                title
                    .font(.title3.weight(.bold))
                    .tracking(-0.35)
                    .foregroundStyle(colors.onSurface)
                if let count {
                    Text(verbatim: L10n.number(count))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(identifier ?? "")
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            trailing()
        }
        .padding(.top, Tokens.Spacing.s2)
    }
}

extension LumenSectionHeading where Trailing == EmptyView {
    init(title: Text, count: Int? = nil, identifier: String? = nil) {
        self.init(title: title, count: count, identifier: identifier) { EmptyView() }
    }
}

/// An iPad place's large heading over its content: the name, bold 34, and one line under it. An iPhone has the
/// navigation bar's large title instead.
struct LumenPlaceHeading: View {
    let title: Text
    let line: Text

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            title
                .font(.largeTitle.weight(.bold))
                .tracking(-0.6)
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            line
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("library.placeHeading")
    }
}

/// The library's own strings, in Lumen/Library/LumenLibrary.xcstrings (en, nl, ar), in the in-app language like
/// `L10n`. The words the library shares with its classic look stay in the main table.
enum LumenLibraryStrings {
    static let table = "LumenLibrary"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

extension EntryKind {
    /// The kind's word as text, for the item menu's heading ("Lecture 14 · Notebook"): the same words as `title`.
    var word: String {
        switch self {
        case .folder: L10n.tr("Folder")
        case .notebook: L10n.tr("Notebook")
        case .note: L10n.tr("Markdown note")
        case .file: L10n.tr("File")
        }
    }
}

/// A place's symbol on its coloured tile, as in the iPhone Notes home's rows (board places/library): Recent slate,
/// Pinned orange, All notes blue, Tags green, Trash gray, the symbol in white.
struct LumenPlaceIcon: View {
    let systemImage: String
    let fill: Color

    var body: some View {
        Image(systemName: systemImage)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Tokens.Ink.inkWhite)
            .frame(width: 30, height: 30)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(fill))
            .accessibilityHidden(true)
    }

    /// The tile colour of a place of the Notes home.
    static func fill(for section: LibrarySection) -> Color {
        switch section {
        case .recent: Tokens.Ink.inkGray
        case .pinned: Tokens.Ink.inkOrange
        case .allNotes: Tokens.Ink.inkBlue
        case .tags: Tokens.Ink.inkGreen
        default: Tokens.Ink.inkGray
        }
    }
}

/// A note's preview on its tile without the placeholders of a template ({{title}}, {{date:MMM D}}, {{cursor}}): they
/// are filled in when a note is made from the template, and on the tile they read as code.
enum LumenPreview {
    /// `lines` without their `{{…}}` tokens, without the lines that held nothing else, the first `count` of them.
    static func withoutTemplateTokens(_ lines: [String], count: Int) -> [String] {
        let cleaned = lines.map { line in
            line.replacingOccurrences(of: #"\{\{[^{}]*\}\}"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
        }
        return Array(cleaned.filter { !$0.isEmpty && $0.rangeOfCharacter(from: .alphanumerics) != nil }.prefix(count))
    }
}
