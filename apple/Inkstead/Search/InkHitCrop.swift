// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// A handwriting hit as ink (flow 5, Search A1 and A4, the prototype's
// results): a strip of the page around the matched word, drawn from the
// page's saved preview, with the word on the highlighter's yellow and
// ringed in the accent. Where the app can't draw it (no word positions, a
// locked notebook) the recognized words stay, with the reason.

/// Where the strip of a page sits around a word, in page points.
enum InkCropGeometry {
    /// Taller than the word so the line around it shows; wide enough for
    /// the words before and after it.
    static func crop(for box: CGRect, page: CGSize) -> CGRect {
        let height = min(page.height, max(box.height * 2.2, 44))
        var y = box.midY - height / 2
        y = min(max(0, y), max(0, page.height - height))
        // The whole line across the page; the view slides it so the word shows.
        return CGRect(x: 0, y: y, width: max(page.width, box.maxX), height: height)
    }

    /// How far to slide a strip `stripWidth` wide in a frame `frameWidth`
    /// wide so the word, starting at `wordX`, sits a third of the way in.
    static func offset(wordX: CGFloat, stripWidth: CGFloat, frameWidth: CGFloat) -> CGFloat {
        guard stripWidth > frameWidth else { return 0 }
        return -min(max(0, wordX - frameWidth / 3), stripWidth - frameWidth)
    }

    /// The union of a hit's word boxes.
    static func union(_ boxes: [InkBox]) -> CGRect? {
        guard let first = boxes.first?.rect else { return nil }
        return boxes.dropFirst().reduce(first) { $0.union($1.rect) }
    }
}

/// A drawn strip and where the word is in it, in the strip's points.
struct InkCrop {
    var image: UIImage
    var word: CGRect
}

enum InkCropLoader {
    private static let cache = NSCache<NSString, UIImage>()

    /// Draws the strip `height` points tall, or says why it can't.
    static func load(
        _ hit: InkSourceHit, library: LibraryBackend, height: CGFloat, background: UIColor, line: UIColor, mark: UIColor
    ) async -> Result<InkCrop, InkCropFailure> {
        guard let pageID = hit.pageID, let box = InkCropGeometry.union(hit.boxes) else { return .failure(.missing) }
        return await Task.detached(priority: .userInitiated) { () -> Result<InkCrop, InkCropFailure> in
            guard let entry = try? library.item(hit.path), entry.kind == .notebook else { return .failure(.missing) }
            // Locked and encrypted notebooks open only through their prompt.
            guard !entry.encrypted, !entry.locked, let id = entry.notebookID else { return .failure(.locked) }
            guard let notebook = try? library.openNotebook(id: id),
                  let page = (try? notebook.pages())?.first(where: { $0.id == pageID }) else { return .failure(.missing) }
            let crop = InkCropGeometry.crop(for: box, page: page.size)
            let scale = height / crop.height
            let word = CGRect(
                x: (box.minX - crop.minX) * scale, y: (box.minY - crop.minY) * scale,
                width: box.width * scale, height: box.height * scale
            )
            let key = "\(hit.path)#\(pageID)#\(page.modifiedMs)#\(Int(box.minX))-\(Int(box.minY))-\(Int(height))" as NSString
            if let cached = cache.object(forKey: key) { return .success(InkCrop(image: cached, word: word)) }
            guard let svg = try? notebook.pageSVG(pageID: pageID), let picture = SVGImage(svg) else { return .failure(.missing) }
            let size = CGSize(width: crop.width * scale, height: height)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 3
            format.opaque = true
            let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                let ctx = context.cgContext
                background.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                ctx.saveGState()
                ctx.scaleBy(x: scale, y: scale)
                ctx.translateBy(x: -crop.minX, y: -crop.minY)
                PaperTemplate.draw(page.template, in: ctx, size: page.size, line: line.cgColor)
                ctx.restoreGState()
                ctx.saveGState()
                ctx.scaleBy(x: scale, y: scale)
                ctx.translateBy(x: -crop.minX, y: -crop.minY)
                picture.draw(in: ctx, rect: CGRect(origin: .zero, size: page.size))
                ctx.restoreGState()
                // The word on the yellow: multiplied, so the ink stays dark on it.
                ctx.saveGState()
                ctx.setBlendMode(.multiply)
                mark.setFill()
                UIBezierPath(roundedRect: word.insetBy(dx: -4, dy: -3), cornerRadius: 6).fill()
                ctx.restoreGState()
            }
            cache.setObject(image, forKey: key)
            return .success(InkCrop(image: image, word: word))
        }.value
    }
}

enum InkCropFailure: Error { case locked, missing }

/// The strip in a result: 50 points of the page with the word ringed.
struct InkHitCrop: View {
    let hit: InkSourceHit
    let library: LibraryBackend

    @State private var crop: InkCrop?
    @State private var failure: InkCropFailure?

    @Environment(\.inkColors) private var colors

    static let height: CGFloat = 50

    var body: some View {
        Group {
            if let crop {
                GeometryReader { geo in
                    let x = InkCropGeometry.offset(wordX: crop.word.minX, stripWidth: crop.image.size.width, frameWidth: geo.size.width)
                    Image(uiImage: crop.image)
                        .resizable()
                        .frame(width: crop.image.size.width, height: Self.height)
                        .overlay(alignment: .topLeading) {
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(colors.accent, lineWidth: 2)
                                .frame(width: crop.word.width + 8, height: crop.word.height + 6)
                                .offset(x: crop.word.minX - 4, y: crop.word.minY - 3)
                        }
                        .offset(x: x)
                }
                .frame(height: Self.height)
                .background(colors.page)
                // Ink reads left to right whatever the layout.
                .environment(\.layoutDirection, .leftToRight)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(colors.outline))
                .accessibilityElement()
                .accessibilityLabel(Text(verbatim: SnippetText.plain(hit.snippet)))
                .accessibilityIdentifier("search.inkCrop")
            } else if let failure {
                // The recognized words, and why there is no ink.
                VStack(alignment: .leading, spacing: 2) {
                    HighlightedSnippet(snippet: hit.snippet).italic()
                    Text(search: failure == .locked
                        ? "Recognized words: the notebook is locked, so its ink is not shown here."
                        : "Recognized words: where they sit on the page is not known.")
                        .font(.caption2)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(colors.page)
                    .frame(height: Self.height)
                    .accessibilityHidden(true)
            }
        }
        .task(id: hit.id) {
            let result = await InkCropLoader.load(
                hit, library: library, height: Self.height, background: UIColor(colors.page),
                line: UIColor(colors.templateLine), mark: UIColor(Tokens.Ink.hlYellow).withAlphaComponent(0.7)
            )
            switch result {
            case .success(let drawn): crop = drawn
            case .failure(let reason): failure = reason
            }
        }
    }
}
