// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The card's page beside it in a review (flow 6 "Review" A3): a card made
// from handwriting keeps a link to its page (`Biology.ink#page=p-…`); the
// page is drawn from its saved preview with the strokes the card came from
// marked.

/// A card's page link, split.
struct CardSourceLink: Equatable {
    var notebookPath: String
    var pageID: String

    /// `Biology.ink#page=p-1` → the notebook and the page; nil for other links.
    init?(_ link: String?) {
        guard let link, let cut = link.range(of: "#page=") else { return nil }
        let path = String(link[..<cut.lowerBound])
        let page = String(link[cut.upperBound...]).components(separatedBy: "|").first ?? ""
        guard !path.isEmpty, !page.isEmpty else { return nil }
        notebookPath = path
        pageID = page
    }
}

struct SourcePageInfo {
    var title: String
    var number: Int
    var size: CGSize
    var image: UIImage
    /// The card's strokes, in page points.
    var marks: [CGRect]
}

enum SourcePageLoader {
    /// Draws the page, or nil when it can't be shown here (gone, or in an
    /// encrypted or locked notebook, which opens only through its prompt).
    static func load(
        _ link: CardSourceLink, block: String, library: LibraryBackend, background: UIColor, line: UIColor
    ) async -> SourcePageInfo? {
        await Task.detached { () -> SourcePageInfo? in
            guard let entry = try? library.item(link.notebookPath), entry.kind == .notebook,
                  !entry.encrypted, !entry.locked, let id = entry.notebookID,
                  let notebook = try? library.openNotebook(id: id),
                  let pages = try? notebook.pages(),
                  let index = pages.firstIndex(where: { $0.id == link.pageID }) else { return nil }
            let page = pages[index]
            let svg = try? notebook.pageSVG(pageID: page.id)
            let marks = ((try? library.study?.pageCardMarks(notebook: id, page: page.id)) ?? [])
                .filter { $0.block == block }.map(\.bbox)
            let scale = min(1, 900 / max(page.width, 1))
            let size = CGSize(width: page.width * scale, height: page.height * scale)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            format.opaque = true
            let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                let ctx = context.cgContext
                background.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                ctx.saveGState()
                ctx.scaleBy(x: scale, y: scale)
                PaperTemplate.draw(page.template, in: ctx, size: page.size, line: line.cgColor)
                ctx.restoreGState()
                if let svg, let picture = SVGImage(svg) {
                    picture.draw(in: ctx, rect: CGRect(origin: .zero, size: size))
                }
            }
            return SourcePageInfo(title: entry.name, number: index + 1, size: page.size, image: image, marks: marks)
        }.value
    }
}

/// The drawer beside the card: the page's name and number, the page with
/// the card's strokes marked, Open and Close.
struct SourcePageView: View {
    let card: FlashcardEntry
    let link: CardSourceLink
    let library: LibraryBackend
    let onOpen: () -> Void
    let onClose: () -> Void
    @Environment(\.inkColors) private var colors
    @State private var info: SourcePageInfo?
    @State private var failed = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "pencil").foregroundStyle(colors.onSurfaceMuted).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(info.map { SL.tr("\($0.title), page \($0.number)") } ?? SL.tr("Source"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(1)
                    Text(s: "The card was made from the marked strokes")
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Button(action: onOpen) { Image(systemName: "arrow.up.right.square") }
                    .accessibilityLabel(Text(s: "Open source"))
                    .accessibilityIdentifier("study.source.open")
                Button(action: onClose) { Image(systemName: "xmark") }
                    .accessibilityLabel(Text(s: "Close"))
                    .accessibilityIdentifier("study.source.close")
            }
            .buttonStyle(.plain)
            .foregroundStyle(colors.onSurface)
            .frame(minHeight: 54)
            .padding(.horizontal, Tokens.Spacing.s4)
            Rectangle().fill(colors.outline).frame(height: 1)
            ScrollView {
                Group {
                    if let info {
                        Image(uiImage: info.image)
                            .resizable()
                            .scaledToFit()
                            .overlay {
                                GeometryReader { geo in
                                    let k = geo.size.width / max(info.size.width, 1)
                                    ForEach(Array(info.marks.enumerated()), id: \.offset) { _, r in
                                        RoundedRectangle(cornerRadius: 6)
                                            .stroke(colors.accent, lineWidth: 2)
                                            .background(RoundedRectangle(cornerRadius: 6).fill(colors.accent.opacity(0.08)))
                                            .frame(width: r.width * k + 12, height: r.height * k + 12)
                                            .offset(x: r.minX * k - 6, y: r.minY * k - 6)
                                    }
                                }
                            }
                            .environment(\.layoutDirection, .leftToRight)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .shadow(color: .black.opacity(0.08), radius: 8, y: 4)
                            .accessibilityLabel(Text(SL.tr("\(info.title), page \(info.number)")))
                    } else if failed {
                        Text(s: "This page can't be shown here.")
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .frame(maxWidth: .infinity, minHeight: 200)
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                    }
                }
                .padding(Tokens.Spacing.s4)
            }
        }
        .background(colors.surfaceSunken)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("study.source")
        .task(id: card.id) {
            info = nil
            failed = false
            let loaded = await SourcePageLoader.load(
                link, block: card.block, library: library,
                background: UIColor(colors.page), line: UIColor(colors.templateLine)
            )
            info = loaded
            failed = loaded == nil
        }
    }
}
