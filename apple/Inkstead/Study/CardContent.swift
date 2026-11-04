// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// A side of a flashcard: Markdown text in the reading font, with image
// embeds (handwriting snapshots as SVG, pictures as PNG) drawn inline and
// cloze gaps shown as a soft box or filled in.

/// The pieces of a card side, line by line.
enum CardPiece: Hashable {
    case text(String)
    case image(String)

    /// Splits Markdown into text runs and image embeds (`![[x]]`, `![](x)`).
    static func parse(_ markdown: String) -> [CardPiece] {
        var out: [CardPiece] = []
        var text: [String] = []
        func flush() {
            let joined = text.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty { out.append(.text(joined)) }
            text = []
        }
        for raw in markdown.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if let target = embedTarget(line) {
                flush()
                out.append(.image(target))
            } else {
                text.append(raw)
            }
        }
        flush()
        return out
    }

    static func embedTarget(_ line: String) -> String? {
        if line.hasPrefix("![["), line.hasSuffix("]]") {
            let inner = line.dropFirst(3).dropLast(2)
            return String(inner.split(separator: "|", maxSplits: 1).first ?? inner).trimmingCharacters(in: .whitespaces)
        }
        if line.hasPrefix("!["), line.hasSuffix(")"), let open = line.range(of: "](") {
            let inner = line[open.upperBound...].dropLast()
            return String(inner.split(separator: " ").first ?? inner).removingPercentEncoding
        }
        return nil
    }
}

/// Resolves and loads card images, kept while the session runs.
@MainActor
final class CardImageCache {
    static let shared = CardImageCache()
    private var images: [String: UIImage] = [:]

    func image(_ target: String, note: String, library: LibraryBackend) -> UIImage? {
        let key = note + "\u{0}" + target
        if let hit = images[key] { return hit }
        let folder = (note as NSString).deletingLastPathComponent
        let candidates = [folder.isEmpty ? target : folder + "/" + target, target]
        for path in candidates {
            guard let url = library.fileURL(for: path), let data = try? Data(contentsOf: url) else { continue }
            let image: UIImage?
            if path.lowercased().hasSuffix(".svg") {
                image = String(data: data, encoding: .utf8).flatMap(SVGImage.init).map(Self.render)
            } else {
                image = UIImage(data: data)
            }
            if let image {
                images[key] = image
                return image
            }
        }
        return nil
    }

    func clear() { images.removeAll() }

    /// An SVG drawn at twice its size, transparent around the ink.
    private static func render(_ svg: SVGImage) -> UIImage {
        let size = CGSize(width: max(svg.viewBox.width, 1), height: max(svg.viewBox.height, 1))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2 * UIScreen.main.scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            svg.draw(in: ctx.cgContext, rect: CGRect(origin: .zero, size: size))
        }
    }
}

/// One side of a card.
struct CardSideView: View {
    let markdown: String
    let notePath: String
    let library: LibraryBackend
    /// A front: the size of a question. A back: a little smaller.
    var prominent = true
    /// Cloze gaps (`[...]` on a front, `==…==` on a back) are boxed.
    var cloze = false
    /// On a deck tile of the shelf: centred, in the size of a headline.
    var tile = false

    @Environment(\.inkColors) private var colors

    private var font: Font {
        if tile { return .reading(.headline, weight: .semibold) }
        return prominent ? .reading(size: 28, weight: .semibold, relativeTo: .title) : .reading(.title2, weight: .semibold)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            ForEach(Array(CardPiece.parse(markdown).enumerated()), id: \.offset) { _, piece in
                switch piece {
                case .text(let text):
                    Text(attributed(text))
                        .font(font)
                        .foregroundStyle(colors.onSurface)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: tile ? .center : .leading)
                case .image(let target):
                    if let image = CardImageCache.shared.image(target, note: notePath, library: library) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: prominent ? 220 : 180)
                            .padding(Tokens.Spacing.s2)
                            .background(colors.page, in: RoundedRectangle(cornerRadius: Tokens.Radius.s))
                            .frame(maxWidth: .infinity, alignment: tile ? .center : .leading)
                            .accessibilityLabel(Text(s: "Handwriting"))
                    } else {
                        Label(target, systemImage: "photo")
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .padding(Tokens.Spacing.s2)
                            .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: Tokens.Radius.s))
                    }
                }
            }
        }
        // Each side takes its own direction (Arabic question, Dutch answer).
        .environment(\.layoutDirection, Self.direction(of: markdown))
    }

    static func direction(of text: String) -> LayoutDirection {
        for scalar in text.unicodeScalars where CharacterSet.letters.contains(scalar) {
            let v = scalar.value
            return (0x0590...0x08FF).contains(v) || (0xFB1D...0xFEFC).contains(v) ? .rightToLeft : .leftToRight
        }
        return AppSettings.shared.isRightToLeft ? .rightToLeft : .leftToRight
    }

    /// Markdown inline styles, with cloze gaps marked.
    private func attributed(_ text: String) -> AttributedString {
        var source = text
        if cloze {
            source = source.replacingOccurrences(of: "[...]", with: "\u{2002}\u{2026}\u{2002}")
        }
        var out = (try? AttributedString(
            markdown: source,
            options: .init(allowsExtendedAttributes: false, interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(source)
        if cloze {
            // `==gap==` (the answer) and the empty gap get a tinted box.
            while let range = out.range(of: "==") {
                out.removeSubrange(range)
                guard let end = out[range.lowerBound...].range(of: "==") else { break }
                let gap = range.lowerBound..<end.lowerBound
                out[gap].backgroundColor = colors.accentContainer
                out[gap].foregroundColor = colors.onAccentContainer
                out.removeSubrange(end)
            }
            if let blank = out.range(of: "\u{2002}\u{2026}\u{2002}") {
                out[blank].backgroundColor = colors.accentContainer
            }
        }
        return out
    }
}
