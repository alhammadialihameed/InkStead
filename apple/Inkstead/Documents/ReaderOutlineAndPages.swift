// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI

// Flow 4 parts the core added in PR #137:
// - Underline and Strikethrough in the selection menu (Mark A1), stored as
//   the core's `underline` and `strikethrough` annotations and drawn as a
//   line under or through the words.
// - "Your outline" (Nav A1): headings of your own beside the book's
//   contents, kept in the annotation document so they sync.
// - "Insert page after" (Main, Nav A2): a lined page of your own after a PDF
//   page, kept in the companion notebook; the PDF file stays the same. The
//   page strip and the page grid list the pages in reading order.

// MARK: - Underline and strikethrough

enum DocMarkStyle {
    /// The line colors of the board (Mark A1): an underline in the blue
    /// highlighter's ink, a strikethrough in red. They are stored with the
    /// mark, so every device draws the same line.
    static let underlineHex = "#3B7DD8FF"
    static let strikethroughHex = "#C2412DFF"

    static func color(for kind: DocMarkKind) -> String {
        kind == .strikethrough ? strikethroughHex : underlineHex
    }

    /// The line drawn for a mark on one line of text, in page points: under
    /// the words a little above the bottom of the line, or through the middle.
    static func line(for rect: CGRect, kind: DocMarkKind) -> CGRect {
        switch kind {
        case .strikethrough:
            let thickness = max(1, rect.height * 0.08)
            return CGRect(x: rect.minX, y: rect.midY - thickness / 2, width: rect.width, height: thickness)
        default:
            let thickness = max(1.2, rect.height * 0.1)
            return CGRect(x: rect.minX, y: rect.maxY - rect.height * 0.08 - thickness / 2, width: rect.width, height: thickness)
        }
    }

    /// The underline's ink for each highlighter color (Mark A2: a highlight
    /// turned into an underline keeps its color, drawn deeper).
    static let underlineInk: [String: String] = [
        "Yellow": "#E0B400FF", "Green": "#5FAE4DFF", "Blue": "#3B7DD8FF", "Pink": "#D9568AFF", "Orange": "#E07B1FFF",
    ]

    /// The line's color: a strikethrough is always red; an underline is the
    /// deeper ink of its highlighter color, or its own color.
    static func stroke(for hex: String, kind: DocMarkKind) -> CGColor {
        var hex = hex
        if kind == .strikethrough {
            hex = strikethroughHex
        } else if let entry = HighlightPalette.entry(for: hex), let ink = underlineInk[entry.name] {
            hex = ink
        }
        let c = InkColor(hex: hex) ?? InkColor(red: 0.23, green: 0.49, blue: 0.85)
        return CGColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: 0.95)
    }

    /// The color a mark gets when it becomes `kind`: a highlight needs a
    /// highlighter color to be read through.
    static func color(_ hex: String, becoming kind: DocMarkKind) -> String? {
        guard kind == .highlight, HighlightPalette.entry(for: hex) == nil else { return nil }
        if InkColor.normalized(hex) == InkColor.normalized(underlineHex) {
            return HighlightPalette.all.first { $0.name == "Blue" }?.hex ?? HighlightPalette.defaultHex
        }
        return HighlightPalette.defaultHex
    }
}

extension PDFReaderModel {
    /// Underlines or strikes through the current text selection, one mark per page.
    func markSelection(_ kind: DocMarkKind) {
        guard let selection = textSelection else { return }
        for part in selection.parts where !part.rects.isEmpty {
            do {
                let quote = allowsCopying ? part.text : ""
                _ = try backend.addAnnotation(kind: kind, page: part.page, rects: part.rects, cfi: nil, quote: quote,
                                              color: DocMarkStyle.color(for: kind), note: "")
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        textSelection = nil
        display?.clearTextSelection()
        reloadHighlights(pages: Set(selection.parts.map(\.page)))
    }

    /// Mark A2: the mark becomes a highlight, an underline or a
    /// strikethrough; notes keep their kind.
    func setKind(_ mark: DocHighlight, _ kind: DocMarkKind) {
        guard mark.kind != kind, mark.kind != .note, kind != .note else { return }
        do {
            try backend.setHighlightKind(id: mark.id, kind: kind)
            if let color = DocMarkStyle.color(mark.color, becoming: kind) {
                try backend.updateHighlight(id: mark.id, color: color, note: nil, fallback: mark)
            }
            reloadHighlights(pages: mark.page.map { [$0] })
            if activeHighlight?.id == mark.id {
                activeHighlight = highlights.first { $0.id == mark.id }
            }
        } catch {
            errorMessage = error.userMessage
        }
    }
}

// MARK: - Your outline

/// A reader with "Your outline": the PDF reader (by page) and the ePub
/// reader (by chapter href).
@MainActor
protocol OwnOutlineHost: AnyObject {
    var ownOutline: [DocOwnOutlineEntry] { get }
    /// What a new heading is called at first: the section on screen.
    var suggestedOutlineTitle: String { get }
    /// "Add this page" (PDF) or "Add this chapter" (ePub).
    var outlineAddLabel: String { get }
    /// Adds the place on screen to your outline under `title`.
    func addOwnOutlineEntry(title: String)
    func updateOwnOutlineEntry(_ entry: DocOwnOutlineEntry, title: String?, level: Int?)
    func removeOwnOutlineEntry(_ entry: DocOwnOutlineEntry)
    func show(_ entry: DocOwnOutlineEntry)
    /// The page label beside an entry; nil where there is none (ePub).
    func placeLabel(_ entry: DocOwnOutlineEntry) -> String?
}

extension PDFReaderModel: OwnOutlineHost {
    var outlineAddLabel: String { CG.tr("Add this page") }

    func show(_ entry: DocOwnOutlineEntry) {
        guard let page = entry.page else { return }
        insertedPageShown = nil
        jump(toPage: page)
    }

    func placeLabel(_ entry: DocOwnOutlineEntry) -> String? {
        entry.page.map(pageLabel)
    }

    /// Adds the current page to your outline under `title`.
    func addOwnOutlineEntry(title: String) {
        let page = insertedPageShown.flatMap(insertedAfterPage) ?? currentPage
        do {
            try backend.setOwnOutlineEntry(id: nil, title: title, level: 1, page: page, href: nil)
            ownOutline = backend.ownOutline()
            toast = CG.tr("Added to your outline")
            scheduleSave()
        } catch {
            errorMessage = error.userMessage
        }
    }

    func updateOwnOutlineEntry(_ entry: DocOwnOutlineEntry, title: String?, level: Int?) {
        do {
            try backend.setOwnOutlineEntry(id: entry.id, title: title ?? entry.title, level: level ?? entry.level,
                                           page: entry.page, href: entry.href)
            ownOutline = backend.ownOutline()
            scheduleSave()
        } catch {
            errorMessage = error.userMessage
        }
    }

    func removeOwnOutlineEntry(_ entry: DocOwnOutlineEntry) {
        do {
            try backend.removeOwnOutlineEntry(id: entry.id)
            ownOutline = backend.ownOutline()
            toast = CG.tr("Removed from your outline")
            scheduleSave()
        } catch {
            errorMessage = error.userMessage
        }
    }

    /// The title a new entry starts with: the section the page is in, else "Page 112".
    var suggestedOutlineTitle: String {
        let page = insertedPageShown.flatMap(insertedAfterPage) ?? currentPage
        if let section = currentSection, section.page != nil {
            return section.title.replacingOccurrences(of: "  ", with: " ")
        }
        return CG.tr("Page \(pageLabel(page))")
    }
}

// MARK: - Inserted pages

/// A tile of the page strip or the page grid: a PDF page or a page inserted
/// after one ("112 +1").
enum ReaderPageEntry: Identifiable, Hashable {
    case pdf(Int)
    /// `number` counts the pages inserted after `after`, from 1.
    case inserted(id: String, after: Int, number: Int)

    var id: String {
        switch self {
        case .pdf(let page): "pdf-\(page)"
        case .inserted(let id, _, _): id
        }
    }
}

extension PDFReaderModel {
    /// The pages in reading order, PDF pages and inserted pages.
    var pageEntries: [ReaderPageEntry] {
        ReaderPages.entries(readingOrder, pageCount: pageCount)
    }

    /// The PDF page an inserted page follows, from 0.
    func insertedAfterPage(_ id: String) -> Int? {
        for entry in pageEntries {
            if case .inserted(id: id, after: let after, number: _) = entry { return after }
        }
        return nil
    }

    /// "112 +1": the page it follows and its place among the pages inserted there.
    func insertedLabel(_ id: String) -> String {
        for entry in pageEntries {
            if case .inserted(id: id, after: let after, number: let number) = entry {
                return "\(pageLabel(after)) +\(L10n.number(number))"
            }
        }
        return "+"
    }

    /// "Insert page after": a lined page after PDF page `page`, shown at once.
    func insertPage(after page: Int) {
        do {
            let id = try backend.insertPageAfter(page, paper: ReaderPages.paper)
            readingOrder = backend.readingOrder()
            textSelection = nil
            display?.clearTextSelection()
            insertedPageShown = id
            toast = CG.tr("Page inserted after \(pageLabel(page)). The PDF file stays the same.")
        } catch {
            errorMessage = error.userMessage
        }
    }

    func deleteInsertedPage(_ id: String) {
        let after = insertedAfterPage(id)
        do {
            try backend.deleteInsertedPage(id)
            forgetInsertedInk(id)
            readingOrder = backend.readingOrder()
            if insertedPageShown == id { insertedPageShown = nil }
            if let after { go(toPage: after) }
            toast = CG.tr("Inserted page deleted")
        } catch {
            errorMessage = error.userMessage
        }
    }

    /// Shows an inserted page over the PDF; the pen in hand writes on it.
    func showInsertedPage(_ id: String) {
        textSelection = nil
        display?.clearTextSelection()
        if tool == .lasso || tool == .excerpt { tool = .select }
        insertedPageShown = id
    }

    /// An inserted page's paper and size, as its ink page has them; lined
    /// at the PDF page's size until it can be read.
    func insertedPaper(_ id: String) -> (paper: String, size: CGSize) {
        let after = insertedAfterPage(id) ?? currentPage
        let fallback = (ReaderPages.paper, backend.pageSize(after))
        guard let info = try? inkPage(inkKey(inserted: id))?.summary() else { return fallback }
        let size = info.width > 0 && info.height > 0 ? info.size : fallback.1
        return (info.template.isEmpty ? ReaderPages.paper : info.template, size)
    }

    /// Back to the PDF, at the page the inserted one follows.
    func closeInsertedPage() {
        guard let id = insertedPageShown else { return }
        let after = insertedAfterPage(id)
        insertedPageShown = nil
        if let after { go(toPage: after) }
    }
}

enum ReaderPages {
    /// The paper of an inserted page: lined, as on the board.
    static let paper = "lined"

    static func entries(_ order: [DocReadingPage], pageCount: Int) -> [ReaderPageEntry] {
        guard !order.isEmpty else { return (0..<pageCount).map { .pdf($0) } }
        var entries: [ReaderPageEntry] = []
        var last = 0
        var number = 0
        for page in order {
            if let pdf = page.pdfPage {
                entries.append(.pdf(pdf))
                last = pdf
                number = 0
            } else if let id = page.inkPage {
                number += 1
                entries.append(.inserted(id: id, after: last, number: number))
            }
        }
        return entries
    }
}

/// The paper of an inserted page (lined unless its ink page says otherwise).
struct InsertedPaper: View {
    let size: CGSize
    var paper = ReaderPages.paper

    @Environment(\.inkColors) private var colors

    var body: some View {
        Canvas { context, canvasSize in
            let scale = canvasSize.width / max(size.width, 1)
            context.withCGContext { ctx in
                ctx.setFillColor(UIColor(colors.page).cgColor)
                ctx.fill(CGRect(origin: .zero, size: canvasSize))
                ctx.scaleBy(x: scale, y: scale)
                PaperTemplate.draw(paper, in: ctx, size: size, line: UIColor(colors.templateLine).cgColor)
            }
        }
        .aspectRatio(size.height > 0 ? size.width / size.height : 0.71, contentMode: .fit)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// An inserted page over the PDF (Main): the paper with "Inserted · after
/// page 112", Back to the PDF page and Delete (which says the PDF stays the same).
struct InsertedPageView: View {
    @Bindable var model: PDFReaderModel
    let id: String

    @Environment(\.inkColors) private var colors
    @State private var confirmsDelete = false

    private var after: Int { model.insertedAfterPage(id) ?? model.currentPage }

    var body: some View {
        VStack(spacing: Tokens.Spacing.s3) {
            HStack(spacing: Tokens.Spacing.s2) {
                InkButton(variant: .secondary) { model.closeInsertedPage() } label: {
                    Label { Text(verbatim: CG.tr("Back to page \(model.pageLabel(after))")) } icon: {
                        Image(systemName: "chevron.backward")
                    }
                }
                .accessibilityIdentifier("pdf.inserted.back")
                Spacer()
                InkButton(variant: .secondary, role: .destructive) { confirmsDelete = true } label: {
                    Label { Text(verbatim: CG.tr("Delete page")) } icon: { Image(systemName: "trash") }
                }
                .accessibilityIdentifier("pdf.inserted.delete")
                // The Dialog element, destructive: Cancel first.
                .inkAlert(Text(verbatim: CG.tr("Delete this inserted page?")), isPresented: $confirmsDelete,
                          message: Text(verbatim: CG.tr("The PDF file stays the same.")),
                          actions: [
                              InkAlertAction(Text("Cancel"), role: .cancel),
                              InkAlertAction(Text(verbatim: CG.tr("Delete page")), role: .destructive) { model.deleteInsertedPage(id) },
                          ])
            }
            // Its own ink page: the reader's pens and eraser write on it.
            let page = model.insertedPaper(id)
            InsertedInkPage(model: model, id: id, paper: page.paper, size: page.size,
                            paperColor: UIColor(colors.page), lineColor: UIColor(colors.templateLine),
                            revision: model.insertedInkRevision)
                .aspectRatio(page.size.height > 0 ? page.size.width / page.size.height : 0.71, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 2))
                .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text("Inserted · after page \(model.pageLabel(after))")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityIdentifier("pdf.inserted.caption")
        }
        .padding(Tokens.Spacing.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.surfaceSunken)
    }
}

/// An inserted page's tile in the page strip and the page grid.
struct InsertedPageTile: View {
    @Bindable var model: PDFReaderModel
    let id: String
    let after: Int
    var width: CGFloat?

    @Environment(\.inkColors) private var colors

    var body: some View {
        let current = model.insertedPageShown == id
        InkTapArea { model.showInsertedPage(id) } label: {
            VStack(spacing: Tokens.Spacing.s1) {
                let page = model.insertedPaper(id)
                InsertedPaper(size: page.size, paper: page.paper)
                    .frame(width: width)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .strokeBorder(current ? colors.accent : colors.outlineStrong, lineWidth: current ? 2.5 : 1)
                    )
                Text(verbatim: model.insertedLabel(id))
                    .font(.caption.weight(current ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(current ? colors.accent : colors.onSurfaceMuted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: CG.tr("Page inserted after \(model.pageLabel(after))")))
        .accessibilityAddTraits(current ? .isSelected : [])
        .accessibilityIdentifier("pdf.inserted.tile")
        .contextMenu {
            InkMenuItemButton(role: .destructive) { model.deleteInsertedPage(id) } label: {
                Label { Text(verbatim: CG.tr("Delete page")) } icon: { Image(systemName: "trash") }
            }
        }
    }
}

/// "Insert a page after this one" at the end of the page strip (Main).
struct InsertPageButton: View {
    @Bindable var model: PDFReaderModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTapArea {
            model.insertPage(after: model.insertedPageShown.flatMap(model.insertedAfterPage) ?? model.currentPage)
        } label: {
            Image(systemName: "plus")
                .font(.body.weight(.semibold))
                .foregroundStyle(colors.accent)
                .frame(width: 44, height: 44)
                .background(Circle().fill(colors.accentContainer))
        }
        .accessibilityLabel(Text(verbatim: CG.tr("Insert a page after this one")))
        .accessibilityIdentifier("pdf.insertPage")
    }
}

// MARK: - Your outline in the contents

/// "Your outline" under the book's contents (Nav A1): "Add this page", your
/// headings with their pages, and the note that they sync with the file.
struct OwnOutlineSection<Host: OwnOutlineHost>: View {
    let model: Host
    /// After a heading was picked (the ePub panel closes).
    var onPicked: () -> Void = {}

    @Environment(\.inkColors) private var colors
    @State private var naming: Naming?
    @State private var draft = ""

    enum Naming: Identifiable {
        case add
        case rename(DocOwnOutlineEntry)

        var id: String {
            switch self {
            case .add: "add"
            case .rename(let entry): entry.id
            }
        }
    }

    private var isAdding: Bool {
        if case .add = naming { return true }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(verbatim: CG.tr("Your outline").localizedUppercase)
                    .font(.caption.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                InkTapArea {
                    draft = model.suggestedOutlineTitle
                    naming = .add
                } label: {
                    Text(verbatim: model.outlineAddLabel)
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: Tokens.Size.hitTarget)
                }
                .foregroundStyle(colors.accent)
                .accessibilityIdentifier("pdf.ownOutline.add")
            }
            .padding(.horizontal, Tokens.Spacing.s2)
            ForEach(model.ownOutline) { entry in
                row(entry)
            }
            Text(verbatim: CG.tr("Your own entries sit next to the book's contents and sync with the file."))
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Tokens.Spacing.s2)
                .padding(.top, Tokens.Spacing.s1)
        }
        .padding(.top, Tokens.Spacing.s3)
        // The Dialog element with its Text field.
        .inkAlert(Text(verbatim: isAdding ? CG.tr("Add to your outline") : CG.tr("Rename")),
                  isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } }),
                  actions: namingActions(naming),
                  field: AnyView(InkTextField(Text(verbatim: CG.tr("Title")), text: $draft).accessibilityIdentifier("pdf.ownOutline.title")))
    }

    /// The Dialog's actions, made while it shows: closing it clears `naming` before an action runs.
    private func namingActions(_ naming: Naming?) -> [InkAlertAction] {
        [
            InkAlertAction(Text("Cancel"), role: .cancel),
            InkAlertAction(Text(verbatim: CG.tr("Save"))) {
                let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty, let naming else { return }
                switch naming {
                case .add: model.addOwnOutlineEntry(title: title)
                case .rename(let entry): model.updateOwnOutlineEntry(entry, title: title, level: nil)
                }
            },
        ]
    }

    private func row(_ entry: DocOwnOutlineEntry) -> some View {
        InkTapArea {
            model.show(entry)
            onPicked()
        } label: {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "pencil.line")
                    .font(.footnote)
                    .foregroundStyle(colors.accent)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                Text(verbatim: entry.title)
                    .font(.subheadline.weight(entry.level <= 1 ? .medium : .regular))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let place = model.placeLabel(entry) {
                    Text(verbatim: place)
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .padding(.leading, CGFloat(min(max(entry.level - 1, 0), 4)) * 14)
            .padding(.trailing, Tokens.Spacing.s2)
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("pdf.ownOutline.entry")
        .contextMenu {
            InkMenuItemButton {
                draft = entry.title
                naming = .rename(entry)
            } label: { Label { Text(verbatim: CG.tr("Rename")) } icon: { Image(systemName: "pencil") } }
            if entry.level <= 1 {
                InkMenuItemButton { model.updateOwnOutlineEntry(entry, title: nil, level: 2) } label: {
                    Label { Text(verbatim: CG.tr("Make it a subheading")) } icon: { Image(systemName: "increase.indent") }
                }
            } else {
                InkMenuItemButton { model.updateOwnOutlineEntry(entry, title: nil, level: 1) } label: {
                    Label { Text(verbatim: CG.tr("Make it a heading")) } icon: { Image(systemName: "decrease.indent") }
                }
            }
            InkMenuItemButton(role: .destructive) { model.removeOwnOutlineEntry(entry) } label: {
                Label { Text(verbatim: CG.tr("Remove from your outline")) } icon: { Image(systemName: "trash") }
            }
        }
        .accessibilityAction(named: Text(verbatim: CG.tr("Rename"))) {
            draft = entry.title
            naming = .rename(entry)
        }
        .accessibilityAction(named: Text(verbatim: CG.tr("Remove from your outline"))) { model.removeOwnOutlineEntry(entry) }
    }
}

// MARK: - Your outline in the ePub reader

extension EpubReaderModel: OwnOutlineHost {
    var outlineAddLabel: String { CG.tr("Add this chapter") }

    var suggestedOutlineTitle: String {
        currentChapter?.title ?? chapter ?? title
    }

    /// The chapter on screen, by its href.
    func addOwnOutlineEntry(title: String) {
        guard let href = position?.href else { return }
        do {
            try backend.setOwnOutlineEntry(id: nil, title: title, level: 1, page: nil, href: Self.bare(href))
            reloadOwnOutline()
            toast = CG.tr("Added to your outline")
        } catch {
            errorMessage = error.userMessage
        }
    }

    func updateOwnOutlineEntry(_ entry: DocOwnOutlineEntry, title: String?, level: Int?) {
        do {
            try backend.setOwnOutlineEntry(id: entry.id, title: title ?? entry.title, level: level ?? entry.level,
                                           page: entry.page, href: entry.href)
            reloadOwnOutline()
        } catch {
            errorMessage = error.userMessage
        }
    }

    func removeOwnOutlineEntry(_ entry: DocOwnOutlineEntry) {
        do {
            try backend.removeOwnOutlineEntry(id: entry.id)
            reloadOwnOutline()
            toast = CG.tr("Removed from your outline")
        } catch {
            errorMessage = error.userMessage
        }
    }

    func show(_ entry: DocOwnOutlineEntry) {
        if let href = entry.href { navigator?.go(toHref: href) }
    }

    func placeLabel(_ entry: DocOwnOutlineEntry) -> String? { nil }

    /// The headings with an href: the ePub's part of your outline.
    func reloadOwnOutline() {
        ownOutline = backend.ownOutline().filter { $0.href != nil }
    }
}

// MARK: - Writing on an inserted page

/// An inserted page's paper and ink, written on with the reader's pens and
/// eraser like a PDF page (its ink is a page of the companion notebook).
struct InsertedInkPage: UIViewRepresentable {
    let model: PDFReaderModel
    let id: String
    let paper: String
    let size: CGSize
    let paperColor: UIColor
    let lineColor: UIColor
    /// Undo, redo and other devices' changes: the ink is read again.
    let revision: Int

    func makeUIView(context: Context) -> InsertedInkCanvas {
        InsertedInkCanvas(model: model, key: model.inkKey(inserted: id))
    }

    func updateUIView(_ canvas: InsertedInkCanvas, context: Context) {
        canvas.key = model.inkKey(inserted: id)
        canvas.paper = paper
        canvas.pageSize = size
        canvas.paperColor = paperColor
        canvas.lineColor = lineColor
        canvas.accessibilityLabel = CG.tr("Inserted page \(model.insertedLabel(id))")
        canvas.reload()
    }
}

/// The canvas of an inserted page: the paper, the strokes, and the pen or
/// eraser in hand (Apple Pencil, or a finger with "Draw with finger").
final class InsertedInkCanvas: UIView {
    private let model: PDFReaderModel
    var key: Int
    var paper = ReaderPages.paper { didSet { if paper != oldValue { setNeedsDisplay() } } }
    var pageSize = Units.a4 { didSet { if pageSize != oldValue { setNeedsLayout(); setNeedsDisplay() } } }
    var paperColor = UIColor.white { didSet { if paperColor != oldValue { setNeedsDisplay() } } } // ink-content: an inserted page's paper, as the PDF page
    var lineColor = UIColor.systemGray4 { didSet { if lineColor != oldValue { setNeedsDisplay() } } }

    private let content = CALayer()
    private let inkLayer = CALayer()
    private let wetLayer = CAShapeLayer()
    private let trailLayer = CAShapeLayer()
    private var strokeLayers: [String: CAShapeLayer] = [:]
    private var activeTouch: UITouch? {
        didSet { if InkPen.shared.isDown != (activeTouch != nil) { InkPen.shared.isDown = activeTouch != nil } }
    }
    private var startTime: TimeInterval = 0
    private var samples: [InkSample] = []
    private var style = InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 1.4)

    init(model: PDFReaderModel, key: Int) {
        self.model = model
        self.key = key
        super.init(frame: .zero)
        isOpaque = true
        contentMode = .redraw
        isMultipleTouchEnabled = true
        content.anchorPoint = .zero
        layer.addSublayer(content)
        for sublayer in [inkLayer, wetLayer, trailLayer] as [CALayer] {
            sublayer.anchorPoint = .zero
            sublayer.actions = ["contents": NSNull(), "path": NSNull(), "sublayers": NSNull()]
            content.addSublayer(sublayer)
        }
        wetLayer.fillRule = .nonZero
        trailLayer.fillColor = nil
        trailLayer.strokeColor = UIColor.systemGray.withAlphaComponent(0.35).cgColor // ink-content: the faint trail of a selection stroke on the page
        trailLayer.lineCap = .round
        trailLayer.lineJoin = .round
        isAccessibilityElement = true
        accessibilityIdentifier = "pdf.inserted.page"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// Page points per view point.
    private var scale: CGFloat { bounds.width / max(pageSize.width, 1) }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        content.bounds = CGRect(origin: .zero, size: pageSize)
        content.position = .zero
        content.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
        let contentsScale = max(traitCollection.displayScale, 1) * max(scale, 0.1)
        for layer in [wetLayer, trailLayer] as [CALayer] { layer.contentsScale = contentsScale }
        for layer in strokeLayers.values { layer.contentsScale = contentsScale }
        CATransaction.commit()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.setFillColor(paperColor.cgColor)
        ctx.fill(bounds)
        ctx.saveGState()
        ctx.scaleBy(x: scale, y: scale)
        PaperTemplate.draw(paper, in: ctx, size: pageSize, line: lineColor.cgColor)
        ctx.restoreGState()
    }

    /// Reads the page's strokes again.
    func reload() {
        let strokes = model.strokes(onPage: key)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        inkLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        strokeLayers = [:]
        add(strokes)
        CATransaction.commit()
        accessibilityValue = strokes.isEmpty ? nil : CG.tr("Ink strokes: \(strokes.count)")
    }

    private func add(_ strokes: [InkStroke]) {
        for stroke in strokes where stroke.outline.count >= 6 {
            let shape = CAShapeLayer()
            shape.path = InkGeometry.path(outline: stroke.outline)
            shape.fillRule = .nonZero
            shape.fillColor = fill(stroke.style, opacity: stroke.opacity)
            shape.contentsScale = wetLayer.contentsScale
            if stroke.style.tool == .highlighter {
                shape.compositingFilter = "multiplyBlendMode"
                inkLayer.insertSublayer(shape, at: 0)
            } else {
                inkLayer.addSublayer(shape)
            }
            strokeLayers[stroke.id] = shape
        }
    }

    private func apply(_ change: InkPageChange) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for id in change.removed {
            strokeLayers[id]?.removeFromSuperlayer()
            strokeLayers[id] = nil
        }
        add(change.added)
        CATransaction.commit()
        accessibilityValue = strokeLayers.isEmpty ? nil : CG.tr("Ink strokes: \(strokeLayers.count)")
    }

    private func fill(_ style: InkStyle, opacity: Float) -> CGColor {
        let color = InkColor(hex: style.color) ?? InkColor(red: 0, green: 0, blue: 0)
        return CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha * Double(opacity))
    }

    // MARK: Input

    private func accepts(_ touch: UITouch) -> Bool {
        switch model.tool {
        case .pen, .eraser: touch.type == .pencil || (touch.type == .direct && model.fingerDraws)
        default: false
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil, let touch = touches.first(where: accepts) else {
            super.touchesBegan(touches, with: event)
            return
        }
        activeTouch = touch
        startTime = touch.timestamp
        samples = []
        append(touch, event: event)
        if case .pen = model.tool {
            style = model.activeStyle
            wetLayer.fillColor = fill(style, opacity: StubGeometry.opacity(for: style.tool))
            wetLayer.compositingFilter = style.tool == .highlighter ? "multiplyBlendMode" : nil
            updateWet(predicted: [])
        } else {
            trailLayer.lineWidth = CGFloat(model.eraserRadius) * 2
            updateTrail()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else {
            super.touchesMoved(touches, with: event)
            return
        }
        append(touch, event: event)
        if case .pen = model.tool {
            let predicted = PenInputSettings.strokePrediction ? (event?.predictedTouches(for: touch) ?? []).map(sample) : []
            updateWet(predicted: predicted)
        } else {
            updateTrail()
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else {
            super.touchesEnded(touches, with: event)
            return
        }
        append(touch, event: event)
        activeTouch = nil
        let points = samples
        samples = []
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if case .pen = model.tool {
            if let stroke = model.commitStroke(page: key, style: style, points: points) {
                apply(InkPageChange(added: [stroke], removed: []))
            }
        } else {
            apply(model.erase(page: key, path: points))
        }
        wetLayer.path = nil
        trailLayer.path = nil
        CATransaction.commit()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else {
            super.touchesCancelled(touches, with: event)
            return
        }
        activeTouch = nil
        samples = []
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wetLayer.path = nil
        trailLayer.path = nil
        CATransaction.commit()
    }

    private func sample(_ touch: UITouch) -> InkSample {
        let location = touch.preciseLocation(in: self)
        let p = CGPoint(x: location.x / max(scale, 0.001), y: location.y / max(scale, 0.001))
        let isPencil = touch.type == .pencil
        let pressure: Float
        if isPencil, touch.maximumPossibleForce > 0 {
            pressure = PenPressure.pencil(force: touch.force, maximum: touch.maximumPossibleForce)
        } else if touch.force > 0, touch.maximumPossibleForce > 0 {
            pressure = Float(min(1, touch.force / touch.maximumPossibleForce))
        } else {
            pressure = -1
        }
        let elapsed = max(0, touch.timestamp - startTime)
        return InkSample(
            x: Float(p.x), y: Float(p.y), pressure: pressure,
            altitude: isPencil ? Float(touch.altitudeAngle) : -1,
            azimuth: isPencil ? Float(touch.azimuthAngle(in: self)) : .nan,
            tMs: UInt32(min(elapsed * 1000, Double(UInt32.max)))
        )
    }

    /// Every coalesced sample, not just the last one (PEN-01).
    private func append(_ touch: UITouch, event: UIEvent?) {
        let coalesced = event?.coalescedTouches(for: touch) ?? []
        for t in coalesced.isEmpty ? [touch] : coalesced {
            let s = sample(t)
            if let last = samples.last, last.x == s.x, last.y == s.y, last.tMs == s.tMs { continue }
            samples.append(s)
        }
    }

    private func updateWet(predicted: [InkSample]) {
        let outline = model.outline(style: style, points: samples + predicted)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wetLayer.path = outline.count >= 6 ? InkGeometry.path(outline: outline) : nil
        CATransaction.commit()
    }

    private func updateTrail() {
        let path = CGMutablePath()
        if let first = samples.first {
            path.move(to: first.point)
            for s in samples.dropFirst() { path.addLine(to: s.point) }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trailLayer.path = path
        CATransaction.commit()
    }
}
