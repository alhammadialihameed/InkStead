// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UIKit

// Selected words in an ePub (flow 4, Mark A1 applied to the ePub): the same selection bar as on a PDF, with the system
// edit menu off. A color, Add note or Underline marks the words and opens the highlight editor by them; Copy keeps
// the words with the book and chapter ("Copied with a link to Timekeeping, ch. 7"); Clip to note sends the passage
// with its chapter to a note; Look up and Search the book open the card and the search panel.

extension EpubReaderModel: ReaderSelectionHost {
    var selectionIDPrefix: String { "epub" }
    var selectedWords: String? { selection?.text }
    /// Books with DRM never open, so the words of an open book may always be copied.
    var allowsCopying: Bool { true }
    var selectionShareText: String? {
        selection.map { EpubPlace.shareText(quote: $0.text, source: sourceLine(href: $0.href), link: sourceLink(href: $0.href)) }
    }
    /// A book has no pages to name; the card names the chapter instead.
    var selectionFlashcardPage: Int { 0 }

    func selectionHighlight(color: String) {
        mark(.highlight, color: color)
    }

    func selectionNote() {
        mark(.highlight, color: HighlightPalette.defaultHex)
    }

    func selectionUnderline() {
        mark(.underline, color: DocMarkStyle.color(for: .underline))
    }

    /// The words with a link back to the chapter, as plain text and as Markdown.
    func selectionCopy() {
        guard let selection else { return }
        UIPasteboard.general.items = [[
            "public.utf8-plain-text": selection.text,
            "net.daringfireball.markdown": EpubPlace.quoteBlock(selection.text, link: sourceLink(href: selection.href)),
        ]]
        selectionCancel()
        showCopiedToast(href: selection.href)
    }

    /// Clip to note: Send to… asks for the note.
    func selectionClip() {
        guard let selection else { return }
        clipping = selection
        selectionCancel()
    }

    func selectionCancel() {
        selection = nil
        navigator?.clearSelection()
    }

    /// "Search the book" (Look up, the selection's More): the search panel with these words.
    func searchBook(_ text: String) {
        let query = ReaderShare.searchQuery(text)
        guard !query.isEmpty else { return }
        selectionCancel()
        searchQuery = query
        search()
        searchRequest += 1
    }

    func notesMatching(_ text: String) -> [DocHighlight] {
        let query = ReaderShare.searchQuery(text)
        guard !query.isEmpty else { return [] }
        return highlights.filter { h in
            [h.quote, h.note].contains { $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }

    // MARK: Marking

    /// Marks the selected words; the editor opens by them (one tap on a color highlights and opens the editor).
    private func mark(_ kind: DocMarkKind, color: String) {
        guard let selection else { return }
        do {
            let made: DocHighlight
            if kind == .highlight {
                made = try backend.addHighlight(page: nil, rects: [], cfi: selection.locator, quote: selection.text, color: color, note: "")
            } else {
                made = try backend.addAnnotation(kind: kind, page: nil, rects: [], cfi: selection.locator, quote: selection.text,
                                                 color: color, note: "")
            }
            anchorFrame = selection.frame
            selectionCancel()
            reloadHighlights()
            activeHighlight = highlights.first { $0.id == made.id } ?? made
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Highlight or Underline in the editor (Mark A2). Strikethrough needs its own page decoration and comes later.
    func setKind(_ mark: DocHighlight, _ kind: DocMarkKind) {
        guard mark.kind != kind, mark.kind != .note, kind != .note else { return }
        do {
            try backend.setHighlightKind(id: mark.id, kind: kind)
            if let color = DocMarkStyle.color(mark.color, becoming: kind) {
                try backend.updateHighlight(id: mark.id, color: color, note: nil, fallback: mark)
            }
            reloadHighlights()
            if activeHighlight?.id == mark.id { activeHighlight = highlights.first { $0.id == mark.id } }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Where the words are from

    /// The number of the chapter a chapter file belongs to ("7"), from the table of contents.
    func chapterNumber(href: String?) -> String? {
        guard let href else { return nil }
        return EpubPlace.chapterNumber(href: href, toc: toc)
    }

    /// "A Short History of Timekeeping, ch. 7", or the title alone when the chapter is unknown.
    func sourceLine(href: String?) -> String {
        guard let number = chapterNumber(href: href) else { return title }
        return L10n.tr("\(title), ch. \(number)")
    }

    /// `[[Book.epub|A Short History of Timekeeping, ch. 7]]`: the link Inkstead and Obsidian open.
    func sourceLink(href: String?) -> String {
        EpubPlace.sourceLink(file: LibraryPath.lastComponent(path), label: sourceLine(href: href))
    }

    /// The copy toast, held 3 s: "Copied with a link to Timekeeping, ch. 7".
    func showCopiedToast(href: String?) {
        if let number = chapterNumber(href: href) {
            toast = L10n.tr("Copied with a link to \(title), ch. \(number)")
        } else {
            toast = L10n.tr("Copied")
        }
        toastSeconds = ReaderToast.copySeconds
    }

    /// "7 · p. 112" under a highlight in the Highlights tab.
    func placeLine(for highlight: DocHighlight) -> String? {
        let info = EpubPlace.locatorInfo(highlight.cfi)
        let number = chapterNumber(href: info.href)
        let page = info.position.map { L10n.tr("p. \($0)") }
        let parts = [number, page].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The highlights in the order of the book.
    var highlightsInBookOrder: [DocHighlight] {
        EpubPlace.inBookOrder(highlights)
    }

    // MARK: Sending on

    /// Clip to note: the passage with its chapter, added at the end of the note.
    func clip(_ selection: EpubSelection, toNote notePath: String) {
        do {
            let note = try library.openNote(notePath)
            let text = note.text()
            let block = EpubPlace.appending(EpubPlace.quoteBlock(selection.text, link: sourceLink(href: selection.href)), to: text)
            try note.replace(start: (text as NSString).length, length: 0, with: block)
            try note.save()
            toast = L10n.tr("Clipped to \(LibraryPath.stem(notePath))")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// A flashcard whose source is the chapter; the deck is named after the book.
    func addFlashcard(front: String, back: String, href: String?) -> Bool {
        do {
            let deck = try FlashcardDeck.add(
                library: library, deck: LibraryPath.stem(path), front: front, back: back, source: sourceLink(href: href)
            )
            toast = L10n.tr("Card added to \(LibraryPath.stem(deck))")
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

/// What the selection bar, the toasts and the Highlights tab say about a place in a book. Pure, so it is tested.
enum EpubPlace {
    /// The chapter number of a chapter file: the number its title starts with ("7 · The pendulum clock"), else its
    /// place among the top-level entries.
    static func chapterNumber(href: String, toc: [DocOutlineItem]) -> String? {
        let bare = EpubReaderModel.bare(href)
        let entries = toc.filter { $0.href.map { EpubReaderModel.sameFile(EpubReaderModel.bare($0), bare) } ?? false }
        guard let first = entries.first else { return nil }
        let top = entries.first { $0.level == 0 } ?? toc.last { $0.level == 0 && $0.index <= first.index }
        guard let top else { return nil }
        if let number = EpubReaderModel.splitNumber(top.title).number { return number }
        return String(toc.filter { $0.level == 0 && $0.index <= top.index }.count)
    }

    /// The href, position and progression in a Readium locator stored as JSON.
    static func locatorInfo(_ json: String?) -> (href: String?, position: Int?, progression: Double?) {
        guard let json, json.hasPrefix("{"), let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return (nil, nil, nil)
        }
        let locations = object["locations"] as? [String: Any]
        let position = (locations?["position"] as? NSNumber)?.intValue
        let progression = (locations?["totalProgression"] as? NSNumber)?.doubleValue
        return (object["href"] as? String, position, progression)
    }

    /// Highlights by where they are in the book; those without a place keep their order at the end.
    static func inBookOrder(_ highlights: [DocHighlight]) -> [DocHighlight] {
        let keyed = highlights.enumerated().map { (offset: $0.offset, highlight: $0.element, at: locatorInfo($0.element.cfi).progression) }
        return keyed.sorted { a, b in
            switch (a.at, b.at) {
            case let (x?, y?): x == y ? a.offset < b.offset : x < y
            case (.some, nil): true
            case (nil, .some): false
            case (nil, nil): a.offset < b.offset
            }
        }.map(\.highlight)
    }

    /// `[[Book.epub|Label]]`, with the characters a wiki link can't hold taken out of the label.
    static func sourceLink(file: String, label: String) -> String {
        let clean = label.replacingOccurrences(of: "|", with: " ").replacingOccurrences(of: "]]", with: "]")
            .replacingOccurrences(of: "[[", with: "[")
        return "[[\(file)|\(clean)]]"
    }

    /// The words as a Markdown quote with the link on its last line.
    static func quoteBlock(_ text: String, link: String) -> String {
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return (lines.map { "> " + $0 } + ["> — " + link]).joined(separator: "\n") + "\n"
    }

    /// `block` after `text`, with one blank line between.
    static func appending(_ block: String, to text: String) -> String {
        if text.isEmpty || text.hasSuffix("\n\n") { return block }
        return (text.hasSuffix("\n") ? "\n" : "\n\n") + block
    }

    /// What Share hands over: "“The words”", the source and the link.
    static func shareText(quote: String, source: String, link: String) -> String {
        let words = quote.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.joined(separator: " ")
        return "“\(words)”\n— \(source)\n\(link)"
    }

    /// Where the selection bar sits: by the words on a wide screen (above them when there is room, else below); at the
    /// bottom of the page on a narrow one, so the words stay in view (QA-4-6).
    static func barCenter(selection: CGRect?, in size: CGSize, barWidth: CGFloat, barHeight: CGFloat, narrow: Bool,
                          margin: CGFloat = 16) -> CGPoint {
        let bottom = CGPoint(x: size.width / 2, y: size.height - barHeight / 2 - margin)
        guard !narrow, let frame = selection, frame.width > 0 || frame.height > 0 else { return bottom }
        let half = barWidth / 2
        let x = min(max(frame.midX, half + margin), max(half + margin, size.width - half - margin))
        var y = frame.minY - 12 - barHeight / 2
        if y - barHeight / 2 < 8 { y = frame.maxY + 24 + barHeight / 2 }
        y = min(max(y, barHeight / 2 + 8), size.height - barHeight / 2 - 8)
        return CGPoint(x: x, y: y)
    }
}

extension EpubSelection: Identifiable {
    var id: String { locator }
}
