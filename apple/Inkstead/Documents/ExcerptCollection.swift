// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The excerpts kept in a collection note (flow 4, Margin A4).
///
/// "Add to collection" puts each excerpt in `Excerpts - File.md` next to the
/// PDF (DOC-10) as a block the core writes: the picture, the text under it
/// as a quote, and the source line with a link to the page.
///
///     ![[_excerpts/Mechanics-p21-k01ab.png]]
///     > The period does not depend on the mass of the bob.
///     > Source: [[Mechanics.pdf#page=21|Mechanics, p. 21]] ^k01ab
///
/// This reads those blocks back; the note itself stays the place they live.
struct ExcerptCollection: Equatable {
    struct Entry: Equatable, Identifiable {
        /// The block id when the core wrote one, else the entry's position.
        var id: String
        /// The picture, as the note links it (relative to the note's folder).
        var image: String?
        /// The text the excerpt caught, one line per quoted line.
        var quote: String
        /// The PDF's file name as linked, such as `Mechanics.pdf`.
        var source: String
        /// The page, from 0.
        var page: Int
        /// "Mechanics, p. 21": the link's own label.
        var label: String
    }

    var entries: [Entry]

    /// How many different files the excerpts come from.
    var sourceCount: Int { Set(entries.map(\.source)).count }

    init(entries: [Entry]) {
        self.entries = entries
    }

    /// Reads the excerpt blocks of a note's text; anything else in the note
    /// (headings, the person's own lines) is left alone.
    init(markdown: String) {
        var entries: [Entry] = []
        var image: String?
        var quote: [String] = []
        for raw in markdown.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("![["), let end = line.range(of: "]]") {
                image = String(line[line.index(line.startIndex, offsetBy: 3)..<end.lowerBound])
                quote = []
            } else if line.hasPrefix(">") {
                let body = line.dropFirst().trimmingCharacters(in: .whitespaces)
                if let source = Self.source(body) {
                    entries.append(Entry(
                        id: source.blockID ?? String(entries.count),
                        image: image, quote: quote.joined(separator: "\n"),
                        source: source.file, page: source.page, label: source.label
                    ))
                    image = nil
                    quote = []
                } else {
                    quote.append(body)
                }
            } else if line.isEmpty {
                // A blank line ends a quote but not the picture above it.
                continue
            } else {
                image = nil
                quote = []
            }
        }
        self.entries = entries
    }

    /// `Source: [[File.pdf#page=N|Label]] ^id`, in any language's word for
    /// "Source" (the core writes it in English).
    private static func source(_ body: String) -> (file: String, page: Int, label: String, blockID: String?)? {
        guard let open = body.range(of: "[["), let close = body.range(of: "]]", range: open.upperBound..<body.endIndex) else {
            return nil
        }
        let link = body[open.upperBound..<close.lowerBound]
        let parts = link.split(separator: "|", maxSplits: 1).map(String.init)
        guard let target = parts.first, let hash = target.range(of: "#page=") else { return nil }
        let file = String(target[..<hash.lowerBound])
        guard let number = Int(target[hash.upperBound...].prefix { $0.isNumber }), number >= 1 else { return nil }
        let label = parts.count > 1 ? parts[1] : "\(LibraryPath.stem(file)), p. \(number)"
        let tail = body[close.upperBound...].trimmingCharacters(in: .whitespaces)
        let blockID = tail.hasPrefix("^") ? String(tail.dropFirst()) : nil
        return (file, number - 1, label, blockID)
    }

    /// The picture's library path, from the note's folder.
    static func imagePath(_ image: String, notePath: String) -> String {
        if image.hasPrefix("/") { return String(image.dropFirst()) }
        return LibraryPath.join(LibraryPath.parent(notePath), image)
    }
}
