// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The bar over selected words on a PDF (flow 4, Mark A1; the pdf-selection-menu element): the five highlight colors,
// then Copy, Add note, Look up, Clip to note, Flashcard and More, in place of the system edit menu. More holds
// Underline, Search the book and Share (P4); Strikethrough is a style in the highlight editor. One row when it fits,
// else the colors over a 3 × 2 grid (iPad below 720 pt, iPhone, accessibility sizes). The bar stays solid on the
// raised surface (decision 1 B).

/// Over a text selection: the highlight colors, then the actions and More.
struct SelectionMenu: View {
    @Bindable var model: PDFReaderModel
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
        .background(shape.fill(colors.surfaceRaised).shadow(color: .black.opacity(0.16), radius: 22, y: 12))
        .overlay(shape.strokeBorder(colors.outline, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Selection"))
        .accessibilityIdentifier("pdf.selectionBar")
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
            InkTapArea { model.highlightSelection(color: entry.hex) } label: {
                Circle()
                    .fill(entry.color)
                    .frame(width: 26, height: 26)
                    .overlay(Circle().strokeBorder(colors.outline, lineWidth: 1))
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .frame(maxWidth: spread ? .infinity : nil)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("\(entry.title) highlight"))
            .accessibilityShowsLargeContentViewer { Text("\(entry.title) highlight") }
            .accessibilityIdentifier("pdf.highlight.\(entry.name.lowercased())")
        }
    }

    private func actionButton(_ item: SelectionAction, fills: Bool) -> some View {
        InkTapArea { run(item) } label: { label(item.title, fills: fills) }
            .disabled(item.needsCopying && !model.allowsCopying)
            .accessibilityIdentifier(item.id)
    }

    /// More: Underline, Search the book and Share (P4).
    private func moreButton(fills: Bool) -> some View {
        InkMenuButton {
            InkMenuItemButton { model.underlineSelection() } label: {
                Label("Underline", systemImage: "underline")
            }
            .accessibilityIdentifier("pdf.mark.underline")
            InkMenuItemButton { searchBook() } label: {
                Label("Search the book", systemImage: "magnifyingglass")
            }
            .accessibilityIdentifier("pdf.selection.searchBook")
            if model.allowsCopying, let selection = model.textSelection {
                ShareLink(item: model.shareText(for: selection)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("pdf.selection.share")
            }
        } label: {
            label("More", fills: fills)
        }
        .accessibilityIdentifier("pdf.selection.more")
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
            model.copySelection()
        case .note:
            model.noteOnSelection()
        case .lookUp:
            guard let text = model.textSelection?.text else { return }
            // B1's call site makes the term from the words only; the card finds its reader here.
            LookUpSource.reader = model
            onLookUp(text)
        case .clip:
            clip()
        case .flashcard:
            guard let selection = model.textSelection else { return }
            onFlashcard(selection.text, selection.firstPage ?? model.currentPage)
            cancel()
        }
    }

    private func searchBook() {
        guard let text = model.textSelection?.text else { return }
        model.searchBook(text)
    }

    private func clip() {
        guard let part = model.textSelection?.parts.first else { return }
        model.tool = .select
        model.excerptArea = ExcerptArea(page: part.page, rect: InkGeometry.union(part.rects).insetBy(dx: -4, dy: -4))
        cancel()
    }

    private func cancel() {
        model.textSelection = nil
        model.display?.clearTextSelection()
    }
}

/// The selection bar's actions before More, in the design's order.
enum SelectionAction: String, CaseIterable, Identifiable {
    case copy, note, lookUp, clip, flashcard

    /// The accessibility identifier the UI tests use.
    var id: String {
        switch self {
        case .copy: "pdf.selection.copy"
        case .note: "pdf.selection.note"
        case .lookUp: "pdf.selection.lookUp"
        case .clip: "pdf.selection.clip"
        case .flashcard: "pdf.selection.flashcard"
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
