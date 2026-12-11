// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The bar over selected words on a PDF or in an ePub (flow 4, Mark A1; the pdf-selection-menu element): the five
// highlight colors, then Copy, Add note, Look up, Clip to note, Flashcard and More, in place of the system edit menu.
// More holds Underline, Search the book and Share (P4); Strikethrough is a style in the highlight editor. One row when
// it fits, else the colors over a 3 × 2 grid (iPad below 720 pt, iPhone, accessibility sizes). The bar stays solid on
// the raised surface (decision 1 B).

/// A reader with selected words: the PDF reader and the ePub reader. The selection bar and the Look up card ask it.
@MainActor
protocol ReaderSelectionHost: AnyObject {
    /// "pdf" or "epub": how the bar's accessibility identifiers start.
    var selectionIDPrefix: String { get }
    /// The selected words, or nil when nothing is selected.
    var selectedWords: String? { get }
    /// Q-DOC-6: whether text may leave the document (Copy, Look up, Flashcard, Share).
    var allowsCopying: Bool { get }
    /// What Share in More hands over: the words and where they are from; nil leaves Share out.
    var selectionShareText: String? { get }
    /// The page or place a flashcard from the selection names.
    var selectionFlashcardPage: Int { get }
    /// The document to search (the Look up card counts the words in it).
    var backend: DocumentBackend { get }

    func selectionHighlight(color: String)
    func selectionCopy()
    func selectionNote()
    func selectionUnderline()
    func selectionClip()
    func selectionCancel()
    /// "Search the book": the search panel with these words.
    func searchBook(_ text: String)
    /// Highlights and notes that hold the words ("My notes" on the Look up card).
    func notesMatching(_ text: String) -> [DocHighlight]
}

/// Over a text selection: the highlight colors, then the actions and More.
struct SelectionMenu<Host: ReaderSelectionHost>: View {
    let model: Host
    /// Lumen (the PDF reader's LumenFlags.pdf, board read/pdf.js `selmenu`): a control on Liquid Glass in a
    /// capsule's corners (the solid token with its edge where glass gives way). Off, the raised card as before.
    var lumen = false
    let onLookUp: (String) -> Void
    let onFlashcard: (String, Int) -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        Group {
            if typeSize.isAccessibilitySize {
                twoRows
            } else {
                ViewThatFits(in: .horizontal) {
                    oneRow
                    twoRows
                }
            }
        }
        .padding(Tokens.Spacing.s1)
        .modifier(SelectionMenuSurface(lumen: lumen, shape: shape))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Selection"))
        .accessibilityIdentifier("\(model.selectionIDPrefix).selectionBar")
    }

    // MARK: Layouts

    /// A wide iPad: dots │ Copy, Add note, Look up, Clip to note, Flashcard, More.
    private var oneRow: some View {
        HStack(spacing: 0) {
            dots(spread: false)
            Rectangle()
                .fill(colors.outline)
                .frame(width: 1, height: 28)
                .padding(.horizontal, Tokens.Spacing.s1)
                .accessibilityHidden(true)
            ForEach(SelectionAction.allCases) { item in
                actionButton(item, fills: false).fixedSize()
            }
            moreButton(fills: false).fixedSize()
        }
        .fixedSize()
    }

    /// The colors on top, then the actions in an even 3 × 2 grid.
    private var twoRows: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) { dots(spread: true) }
            Rectangle().fill(colors.outline).frame(height: 1).accessibilityHidden(true)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 3), spacing: 0) {
                ForEach(SelectionAction.allCases) { item in actionButton(item, fills: true) }
                moreButton(fills: true)
            }
        }
    }

    // MARK: Parts

    private func dots(spread: Bool) -> some View {
        ForEach(HighlightPalette.all) { entry in
            InkTapArea { model.selectionHighlight(color: entry.hex) } label: {
                Circle()
                    .fill(entry.color)
                    .frame(width: 26, height: 26)
                    // Colors for color blindness: the color's shape too.
                    .highlightMark(entry.name)
                    .overlay(Circle().strokeBorder(colors.outlineStrong, lineWidth: 1))
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .frame(maxWidth: spread ? .infinity : nil)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("\(entry.title) highlight"))
            .accessibilityShowsLargeContentViewer { Text("\(entry.title) highlight") }
            .accessibilityIdentifier("\(model.selectionIDPrefix).highlight.\(entry.name.lowercased())")
        }
    }

    private func actionButton(_ item: SelectionAction, fills: Bool) -> some View {
        InkTapArea { run(item) } label: { label(item.title, fills: fills) }
            .disabled(item.needsCopying && !model.allowsCopying)
            .accessibilityIdentifier(item.identifier(model.selectionIDPrefix))
    }

    /// More: Underline, Search the book and Share (P4).
    private func moreButton(fills: Bool) -> some View {
        InkMenuButton {
            InkMenuItemButton { model.selectionUnderline() } label: {
                Label("Underline", systemImage: "underline")
            }
            .accessibilityIdentifier("\(model.selectionIDPrefix).mark.underline")
            InkMenuItemButton { searchBook() } label: {
                Label("Search the book", systemImage: "magnifyingglass")
            }
            .accessibilityIdentifier("\(model.selectionIDPrefix).selection.searchBook")
            if model.allowsCopying, let text = model.selectionShareText {
                ShareLink(item: text) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("\(model.selectionIDPrefix).selection.share")
            }
        } label: {
            label("More", fills: fills)
        }
        .accessibilityIdentifier("\(model.selectionIDPrefix).selection.more")
    }

    private func label(_ title: LocalizedStringKey, fills: Bool) -> some View {
        Text(title)
            .font(.subheadline.weight(.medium))
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .foregroundStyle(colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s2)
            .frame(maxWidth: fills ? .infinity : nil, minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
    }

    // MARK: Actions

    private func run(_ item: SelectionAction) {
        switch item {
        case .copy:
            model.selectionCopy()
        case .note:
            model.selectionNote()
        case .lookUp:
            guard let text = model.selectedWords else { return }
            // B1's call site makes the term from the words only; the card finds its reader here.
            LookUpSource.reader = model
            onLookUp(text)
        case .clip:
            model.selectionClip()
        case .flashcard:
            guard let text = model.selectedWords else { return }
            onFlashcard(text, model.selectionFlashcardPage)
            model.selectionCancel()
        }
    }

    private func searchBook() {
        guard let text = model.selectedWords else { return }
        model.searchBook(text)
    }
}

// MARK: - The PDF reader as a selection host

extension PDFReaderModel: ReaderSelectionHost {
    var selectionIDPrefix: String { "pdf" }
    var selectedWords: String? { textSelection?.text }
    var selectionShareText: String? { textSelection.map { shareText(for: $0) } }
    var selectionFlashcardPage: Int { textSelection?.firstPage ?? currentPage }

    func selectionHighlight(color: String) { highlightSelection(color: color) }
    func selectionCopy() { copySelection() }
    func selectionNote() { noteOnSelection() }
    func selectionUnderline() { underlineSelection() }

    /// Clip to note: the words' area as an excerpt, which asks where it goes.
    func selectionClip() {
        guard let part = textSelection?.parts.first else { return }
        tool = .select
        excerptArea = ExcerptArea(page: part.page, rect: InkGeometry.union(part.rects).insetBy(dx: -4, dy: -4))
        selectionCancel()
    }

    func selectionCancel() {
        textSelection = nil
        display?.clearTextSelection()
    }
}

/// The selection bar's actions before More, in the design's order.
enum SelectionAction: String, CaseIterable, Identifiable {
    case copy, note, lookUp, clip, flashcard

    /// The accessibility identifier the UI tests use, in the PDF reader.
    var id: String { identifier("pdf") }

    /// The accessibility identifier in a reader: "pdf.selection.copy", "epub.selection.copy".
    func identifier(_ prefix: String) -> String {
        switch self {
        case .copy: "\(prefix).selection.copy"
        case .note: "\(prefix).selection.note"
        case .lookUp: "\(prefix).selection.lookUp"
        case .clip: "\(prefix).selection.clip"
        case .flashcard: "\(prefix).selection.flashcard"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .copy: "Copy"
        case .note: "Add note"
        case .lookUp: "Look up"
        case .clip: "Clip to note"
        case .flashcard: "Flashcard"
        }
    }

    /// Q-DOC-6: no text leaves a PDF that forbids copying.
    var needsCopying: Bool { self == .copy || self == .lookUp || self == .flashcard }
}

/// The words a selection hands on: to Share, and to the search panel.
enum ReaderShare {
    /// The longest search "Search the book" starts with.
    static let maxQuery = 100

    /// "“The pendulum swings…”" and where it is from, with the link Obsidian and Inkstead open at that page.
    static func text(quote: String, title: String, page: Int, link: String) -> String {
        let words = quote.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.joined(separator: " ")
        return "“\(words)”\n— " + L10n.tr("\(title), p. \(page + 1)") + "\n" + link
    }

    /// The selection as one line to search for: spaces and line breaks folded, at most `maxQuery` characters.
    static func searchQuery(_ text: String) -> String {
        let folded = text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
        return String(folded.prefix(maxQuery)).trimmingCharacters(in: .whitespaces)
    }
}

/// The selection menu's surface: the raised card with its edge, or (Lumen) glass with the card shadow except in
/// e-ink mode.
private struct SelectionMenuSurface: ViewModifier {
    let lumen: Bool
    let shape: RoundedRectangle

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink

    func body(content: Content) -> some View {
        if lumen {
            let glass = RoundedRectangle(cornerRadius: Tokens.Radius.l + 6, style: .continuous)
            content
                .lumenGlass(in: glass, interactive: false)
                .shadow(color: .black.opacity(eink ? 0 : 0.16), radius: 22, y: 12)
        } else {
            content
                .background(shape.fill(colors.surfaceRaised).shadow(color: .black.opacity(0.16), radius: 22, y: 12))
                .overlay(shape.strokeBorder(colors.outlineStrong, lineWidth: 1))
        }
    }
}
