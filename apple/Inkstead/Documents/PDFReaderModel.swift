// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import PDFKit
import SwiftUI
import UIKit

/// How long the reader's toasts stay.
enum ReaderToast {
    /// Copy toasts (flow 4 pdf-copied).
    static let copySeconds: Double = 3
}

/// What a finger or the pencil does on a PDF page.
enum ReaderTool: Equatable, Hashable {
    /// Select text, tap highlights and form fields; the pencil selects too.
    case select
    case pen(InkTool)
    case eraser
    /// DOC-10: draw a loop around a part to clip into a note (Margin A3).
    case excerpt
    /// Circle ink on the page to select it, then drag it (flow 4, Read A1).
    case lasso

    var drawsInk: Bool {
        if case .pen = self { return true }
        return false
    }

    /// Tools that take the pencil away from text selection.
    var capturesPencil: Bool { self != .select }

    /// What the Apple Pencil does with this tool on: while reading it writes with the last pen (P1, as in Notes and
    /// Books); a finger still selects text there.
    func pencilTool(lastPen: InkTool) -> ReaderTool {
        self == .select ? .pen(lastPen) : self
    }
}

/// A text selection on the PDF, split per page.
struct PDFTextSelection: Equatable {
    struct Part: Equatable {
        var page: Int
        var rects: [CGRect]
        var text: String
    }

    var parts: [Part]
    var text: String { parts.map(\.text).joined(separator: " ") }
    var firstPage: Int? { parts.first?.page }
}

/// An area picked with the Excerpt Pen.
struct ExcerptArea: Identifiable, Equatable {
    let id = UUID()
    var page: Int
    var rect: CGRect
    /// The loop the pen drew around it (Margin A3), in visible page space;
    /// empty when the area came from a text selection.
    var loop: [CGPoint] = []
    /// Shown as a menu by the loop rather than as a sheet.
    var fromPen: Bool { !loop.isEmpty }
}

/// The loop of the Excerpt Pen and the lasso: what it closes around.
enum PenLoop {
    /// The loop's bounding box, nil when it is too small to mean anything.
    static func bounds(_ points: [CGPoint], minimum: CGFloat = 8) -> CGRect? {
        guard points.count >= 4 else { return nil }
        let xs = points.map(\.x), ys = points.map(\.y)
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max(),
              maxX - minX >= minimum, maxY - minY >= minimum else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// The loop as a closed path.
    static func path(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        path.closeSubpath()
        return path
    }

    /// The flat x, y list the core's lasso takes.
    static func polygon(_ points: [CGPoint]) -> [Float] {
        points.flatMap { [Float($0.x), Float($0.y)] }
    }
}

/// Strokes picked with the lasso on one page.
struct LassoSelection: Equatable {
    var page: Int
    var ids: [String]
    /// Their bounds in visible page space.
    var bounds: CGRect
}

/// What the PDF view shows; the model calls it to move and repaint.
@MainActor
protocol PDFReaderDisplay: AnyObject {
    func go(toPage page: Int, rect: CGRect?)
    func refreshOverlays(pages: Set<Int>?)
    func reloadLayout()
    func clearTextSelection()
    func applyToolMode()
    /// The page that takes most of the view, nil before the first layout.
    func visiblePageIndex() -> Int?
    /// Where a highlight is on screen, in the reader view's space, for the editor's popover.
    func screenFrame(for highlight: DocHighlight) -> CGRect?
}

/// Only read after PDFKit has confirmed access. Keep the synchronous fallback
/// for callers constructing a model from an already open document.
struct PDFOpeningState {
    let title: String
    let presets: [InkPreset]
    let readingPage: Int?
    let bookmarks: [DocumentBookmark]

    init(library: LibraryBackend, backend: DocumentBackend) {
        title = backend.title()
        presets = (try? library.penPresets()) ?? []
        readingPage = backend.readingPage()
        bookmarks = backend.bookmarks().filter { $0.page != nil }.sorted { ($0.page ?? 0) < ($1.page ?? 0) }
    }
}

/// The open PDF: the core document, PDFKit's document for display, ink pages,
/// highlights, search and form values (DOC-01 to DOC-06, DOC-10, DOC-15).
@MainActor
@Observable
final class PDFReaderModel {
    let library: LibraryBackend
    let backend: DocumentBackend
    let pdf: PDFDocument
    let path: String
    let title: String
    let pageCount: Int
    /// Q-DOC-6: no text leaves a PDF that forbids copying.
    let allowsCopying: Bool
    /// DOC-01: annotating works anyway, but exporting with notes is refused.
    let allowsAnnotatedExport: Bool

    private(set) var currentPage = 0
    /// Set by `closeNow`: page changes after it are not recorded.
    @ObservationIgnored private(set) var isClosing = false
    var tool: ReaderTool = .select {
        didSet {
            guard tool != oldValue else { return }
            if tool != .select { textSelection = nil; display?.clearTextSelection() }
            if tool != .lasso, lassoSelection != nil { lassoSelection = nil; display?.refreshOverlays(pages: nil) }
            if tool != .excerpt, excerptArea?.fromPen == true { excerptArea = nil; excerptFrame = nil }
            if case .pen(let pen) = tool { lastPen = pen }
            display?.applyToolMode()
        }
    }
    /// The pen the Annotate button picks up again (flow 4, Read A1).
    private(set) var lastPen: InkTool = .ballpoint
    /// The text selection on screen, in the reader view's space, so the
    /// selection menu can sit next to it (flow 4, Mark A1).
    var selectionFrame: CGRect?
    /// The page before a jump from the sidebar, search or the scrubber, for
    /// the "Back to page" pill (flow 4, Nav A4).
    private(set) var backPage: Int?
    private(set) var styles: [InkTool: InkStyle]
    var eraserRadius: Float = 8
    var fingerDraws = false

    private(set) var outline: [DocOutlineItem] = []
    private(set) var highlights: [DocHighlight] = []
    /// Bookmarked pages (DOC-04), kept in `File.pdf.md` by the core.
    private(set) var bookmarks: [DocumentBookmark] = []
    private(set) var bookmarkedPages: Set<Int> = []
    private(set) var highlightsByPage: [Int: [DocHighlight]] = [:]
    /// "Your outline" (Nav A1): the reader's own headings, in page order.
    var ownOutline: [DocOwnOutlineEntry] = []
    /// PDF pages and the pages inserted after them (Nav A2), in reading order.
    var readingOrder: [DocReadingPage] = []
    /// The inserted page shown over the PDF, by its ink page id.
    var insertedPageShown: String?
    var textSelection: PDFTextSelection?
    /// The highlight whose editor is open (a tap on it, a color in the selection bar, Add note, Underline). Its frame
    /// on screen becomes the spot the editor's popover points at.
    var activeHighlight: DocHighlight? {
        didSet {
            guard let activeHighlight, activeHighlight.id != oldValue?.id, textSelection == nil else { return }
            if let frame = display?.screenFrame(for: activeHighlight) { selectionFrame = frame }
        }
    }
    /// A web link in the PDF waiting for "Open the link in Safari?".
    var pendingLink: URL?
    /// Goes up when Look up or the selection's More asks for the search panel ("Search the book").
    private(set) var searchRequest = 0
    /// P1: the Apple Pencil writes while reading, with the last pen.
    var pencilWritesWhileReading = true
    var excerptArea: ExcerptArea?
    /// Strokes the lasso holds: their page, ids and bounds in visible page space.
    var lassoSelection: LassoSelection?
    /// The share of the page while its edge is being pulled (Margin A2).
    var marginPull: Double?
    var showsMarginSheet = false
    /// Where the excerpt loop sits on screen, for the excerpt menu (Margin A3).
    var excerptFrame: CGRect?
    /// The toast offers to show the excerpt collection (Margin A4).
    var toastShowsCollection = false
    /// Goes up when an excerpt lands in a note, so an open collection reads again.
    private(set) var excerptRevision = 0

    var searchQuery = ""
    private(set) var searchHits: [DocSearchHit] = []
    private(set) var hitsByPage: [Int: [DocSearchHit]] = [:]
    private(set) var isSearching = false
    var focusedHit: DocSearchHit?

    private(set) var hasForm = false
    var showsFormFields = true
    private var fieldsByPage: [Int: [DocFormField]] = [:]
    /// Pages whose fields couldn't be read: they're never cached as "no fields", and nothing on them can be edited.
    private(set) var unreadableFieldPages: Set<Int> = []
    @ObservationIgnored private var lastReadFields: [Int: [DocFormField]] = [:]
    /// Typed text the core hasn't accepted yet, by field id. A rebuilt field shows it, so typing is never only on screen.
    @ObservationIgnored private(set) var fieldDrafts: [String: FieldDraft] = [:]
    /// Why the core didn't take an answer, by field id.
    private(set) var fieldProblems: [String: String] = [:]

    /// Margin widths per page, read by MarginPDFPage on PDFKit's threads.
    @ObservationIgnored let marginTable = MarginTable()
    private var inkPages: [Int: PageBackend] = [:]
    /// The ink keys of inserted pages, by ink page id: below zero, so they
    /// never meet a PDF page's index.
    @ObservationIgnored private var insertedKeys: [String: Int] = [:]
    /// Goes up when an inserted page's ink changed by undo or redo.
    private(set) var insertedInkRevision = 0
    private(set) var annotationRevision = 0
    private var highlightRevision = 0
    private var inkHistory: [Int] = []
    private var redoHistory: [Int] = []
    private(set) var canUndo = false
    private(set) var canRedo = false
    /// Pages with ink this session, for the dots in the page grid.
    private(set) var inkedPages: Set<Int> = []

    var errorMessage: String?
    var toast: String? {
        didSet { if toast != oldValue { toastSeconds = nil } }
    }
    /// How long this toast stays, when not the usual hold: copy toasts stay 3 s (flow 4 pdf-copied).
    private(set) var toastSeconds: Double?

    /// Flow 4 (`4:pdf-takeover`): prompt when the current page has annotations created by another app.
    var externalAnnotationPrompt: PDFExternalTakeoverPrompt?
    var askAgainForExternalAnnotations: Bool = {
        if UserDefaults.standard.object(forKey: PDFExternalAnnotationDetector.askAgainDefaultsKey) == nil {
            return true
        }
        return UserDefaults.standard.bool(forKey: PDFExternalAnnotationDetector.askAgainDefaultsKey)
    }() {
        didSet {
            UserDefaults.standard.set(askAgainForExternalAnnotations, forKey: PDFExternalAnnotationDetector.askAgainDefaultsKey)
        }
    }
    private(set) var externalTakeoverCompletedCount = 0
    @ObservationIgnored private var handledExternalAnnotationPages: Set<Int> = []
    @ObservationIgnored private var suppressedExternalPromptForDocument = false

    @ObservationIgnored weak var display: PDFReaderDisplay?
    /// Flow 10: text recognized on scanned pages (ScanOCR.swift).
    @ObservationIgnored weak var ocr: DocumentOCR?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private let queue = DispatchQueue(label: "org.inkstead.document", qos: .userInitiated)

    init(library: LibraryBackend, backend: DocumentBackend, pdf: PDFDocument, opening: PDFOpeningState? = nil) {
        self.library = library
        self.backend = backend
        self.pdf = pdf
        path = backend.path
        let initial = opening ?? PDFOpeningState(library: library, backend: backend)
        title = initial.title.isEmpty ? LibraryPath.stem(backend.path) : initial.title
        pageCount = pdf.pageCount
        allowsCopying = pdf.allowsCopying
        allowsAnnotatedExport = pdf.allowsDocumentChanges || pdf.allowsCommenting
        var styles: [InkTool: InkStyle] = [
            .ballpoint: InkStyle(tool: .ballpoint, color: InkPalette.pens[2].hex, width: Float(Units.mm(0.5))),
            .fountain: InkStyle(tool: .fountain, color: InkPalette.pens[0].hex, width: Float(Units.mm(0.7))),
            .pencil: InkStyle(tool: .pencil, color: InkPalette.pens[1].hex, width: Float(Units.mm(0.6))),
            .highlighter: InkStyle(tool: .highlighter, color: InkPalette.highlighters[0].hex, width: Float(Units.mm(5))),
        ]
        // The pen box's presets give the starting style of each pen (PEN-09).
        for preset in initial.presets where styles[preset.style.tool] != nil {
            styles[preset.style.tool] = preset.style
        }
        self.styles = styles
        bookmarks = initial.bookmarks
        bookmarkedPages = Set(initial.bookmarks.compactMap(\.page))
        // Answers that weren't taken when this form was last open come back into their fields.
        fieldDrafts = FormDrafts.shared.take(draftKey)
    }

    // MARK: Loading

    /// Reads outline, highlights, margins and form fields off the main thread.
    func load() {
        let initialRevision = highlightRevision
        let backend = backend
        let pageCount = pageCount
        let margins = self.marginTable
        Task.detached(priority: .userInitiated) { [weak self] in
            let outline = (try? backend.outline()) ?? []
            let highlights = (try? backend.highlights()) ?? []
            let own = backend.ownOutline()
            let order = backend.readingOrder()
            var widths: [Int: CGFloat] = [:]
            for page in 0..<pageCount {
                let width = backend.margin(page)
                if width > 0 { widths[page] = width }
            }
            margins.replace(widths)
            // A form shows on its first pages in practice; look at up to 20.
            // A page whose fields can't be read is left out: it is not "no fields", and the page asks again (#1225).
            var fields: [Int: [DocFormField]] = [:]
            var unreadable: Set<Int> = []
            for page in 0..<min(pageCount, 20) {
                do { fields[page] = try backend.formFields(page) } catch { unreadable.insert(page) }
            }
            await MainActor.run {
                guard let self else { return }
                self.outline = outline.isEmpty ? self.pdfKitOutline() : outline
                self.ownOutline = own
                self.readingOrder = order
                // Loading outlines and forms can finish after the first edit.
                if self.highlightRevision == initialRevision { self.setHighlights(highlights) }
                self.fieldsByPage.merge(fields) { _, new in new }
                self.lastReadFields.merge(fields) { _, new in new }
                self.unreadableFieldPages.subtract(fields.keys)
                self.unreadableFieldPages.formUnion(unreadable)
                self.hasForm = self.fieldsByPage.values.contains { !$0.isEmpty }
                if !widths.isEmpty { self.display?.reloadLayout() }
                self.display?.refreshOverlays(pages: nil)
                self.inspectExternalAnnotations(onPage: self.currentPage)
            }
        }
    }

    /// PDFKit's outline, when the core has none to give.
    private func pdfKitOutline() -> [DocOutlineItem] {
        guard let root = pdf.outlineRoot else { return [] }
        var items: [DocOutlineItem] = []
        func walk(_ node: PDFOutline, level: Int) {
            for i in 0..<node.numberOfChildren {
                guard let child = node.child(at: i) else { continue }
                let page = child.destination?.page.map { pdf.index(for: $0) }
                items.append(DocOutlineItem(index: items.count, title: child.label ?? "", level: level, page: page, href: nil))
                if items.count < 5000 { walk(child, level: level + 1) }
            }
        }
        walk(root, level: 0)
        return items
    }

    private func setHighlights(_ list: [DocHighlight]) {
        highlightRevision += 1
        annotationRevision += 1
        highlights = list.sorted { ($0.page ?? 0, $0.bounds.minY, $0.bounds.minX) < ($1.page ?? 0, $1.bounds.minY, $1.bounds.minX) }
        highlightsByPage = Dictionary(grouping: highlights.filter { $0.page != nil }) { $0.page ?? 0 }
    }

    // MARK: Pages

    func pageSpace(_ page: PDFPage) -> PageSpace {
        let crop = (page as? MarginPDFPage)?.originalCrop ?? page.bounds(for: .cropBox)
        return PageSpace(crop: crop, rotation: page.rotation)
    }

    func index(of page: PDFPage) -> Int {
        pdf.index(for: page)
    }

    func pageDidChange(to index: Int) {
        // Once closing, the view may still scroll or resize while it animates
        // away; that is not where the person stopped reading (item C1).
        guard !isClosing, index != currentPage, (0..<pageCount).contains(index) else { return }
        currentPage = index
        if index == backPage { backPage = nil }
        UserDefaults.standard.set(index, forKey: Self.positionKey(path))
        inspectExternalAnnotations(onPage: index)
    }

    // MARK: Another app's annotations (4:pdf-takeover, 4:pdf-takeover-done)

    /// Inspects `page` for annotations created by another PDF app and raises the takeover prompt when needed.
    func inspectExternalAnnotations(onPage page: Int, force: Bool = false) {
        guard (0..<pageCount).contains(page), let pdfPage = pdf.page(at: page) else {
            externalAnnotationPrompt = nil
            return
        }
        if !force {
            if suppressedExternalPromptForDocument || handledExternalAnnotationPages.contains(page) {
                if externalAnnotationPrompt?.page != page { externalAnnotationPrompt = nil }
                return
            }
        }
        let external = PDFExternalAnnotationDetector.externalAnnotations(on: pdfPage)
        guard !external.isEmpty else {
            if externalAnnotationPrompt?.page == page { externalAnnotationPrompt = nil }
            return
        }
        externalAnnotationPrompt = PDFExternalTakeoverPrompt(page: page, count: external.count)
    }

    /// Converts another app's annotations on `page` into editable Inkstead highlights/notes and ink strokes.
    @discardableResult
    func takeOverExternalAnnotations(onPage page: Int) -> Int {
        guard (0..<pageCount).contains(page), let pdfPage = pdf.page(at: page) else { return 0 }
        let external = PDFExternalAnnotationDetector.externalAnnotations(on: pdfPage)
        guard !external.isEmpty else {
            externalAnnotationPrompt = nil
            return 0
        }
        let space = pageSpace(pdfPage)
        var converted = 0
        var inkPage: PageBackend?

        for annotation in external {
            let subtype = PDFExternalAnnotationDetector.normalizedSubtype(of: annotation)
            let hex = PDFExternalAnnotationDetector.hexColor(from: annotation.color)
            if subtype == "Ink" {
                let paths = PDFExternalAnnotationDetector.inkStrokes(from: annotation, in: space)
                if !paths.isEmpty {
                    do {
                        let pageBackend: PageBackend
                        if let existing = inkPage {
                            pageBackend = existing
                        } else if let opened = inkPages[page] {
                            pageBackend = opened
                            inkPage = opened
                        } else {
                            let opened = try backend.openInkPage(page)
                            inkPages[page] = opened
                            pageBackend = opened
                            inkPage = opened
                        }
                        let width = Float(max(1.0, annotation.border?.lineWidth ?? 2.0))
                        let style = InkStyle(tool: .ballpoint, color: hex, width: width)
                        for strokePoints in paths {
                            _ = try pageBackend.addStroke(style: style, points: strokePoints)
                        }
                        inkedPages.insert(page)
                        pdfPage.removeAnnotation(annotation)
                        converted += 1
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            } else {
                let visibleRect = space.toVisible(annotation.bounds)
                let quote = pdfPage.selection(for: annotation.bounds)?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let note = annotation.contents?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let kind = PDFExternalAnnotationDetector.markKind(for: annotation)
                do {
                    _ = try backend.addAnnotation(
                        kind: kind,
                        page: page,
                        rects: [visibleRect],
                        cfi: nil,
                        quote: quote,
                        color: hex,
                        note: note
                    )
                    pdfPage.removeAnnotation(annotation)
                    converted += 1
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }

        if let inkPage {
            try? inkPage.save()
        }
        if let updated = try? backend.highlights() {
            setHighlights(updated)
        }
        try? backend.save()

        handledExternalAnnotationPages.insert(page)
        if !askAgainForExternalAnnotations {
            suppressedExternalPromptForDocument = true
        }
        externalAnnotationPrompt = nil
        externalTakeoverCompletedCount += converted
        if converted > 0 {
            toast = L10n.tr("Annotations taken over. You can edit them here.")
            display?.refreshOverlays(pages: [page])
        }
        return converted
    }

    /// Dismisses the takeover prompt for the current page without modifying its annotations.
    func dismissExternalAnnotationPrompt() {
        if let page = externalAnnotationPrompt?.page {
            handledExternalAnnotationPages.insert(page)
        }
        if !askAgainForExternalAnnotations {
            suppressedExternalPromptForDocument = true
        }
        externalAnnotationPrompt = nil
    }

    /// Goes to a page and offers the way back to where the reader was.
    func jump(toPage page: Int) {
        let from = currentPage
        go(toPage: page)
        if page != from { backPage = from }
    }

    func goBack() {
        guard let page = backPage else { return }
        backPage = nil
        go(toPage: page)
    }

    func dismissBack() {
        backPage = nil
    }

    func go(toPage page: Int) {
        let page = min(max(0, page), max(0, pageCount - 1))
        display?.go(toPage: page, rect: nil)
    }

    /// The page to open at: another device's position, else this device's last one (DOC-01).
    func startPage(requested: String?) -> Int {
        startPage(requested: requested, readingPage: backend.readingPage())
    }

    func startPage(requested: String?, readingPage: Int?) -> Int {
        if let requested, let page = Int(requested), (0..<pageCount).contains(page) { return page }
        // The core keeps the newest position of all devices (DOC-01, DOC-07).
        if let page = readingPage, (0..<pageCount).contains(page) { return page }
        let stored = UserDefaults.standard.integer(forKey: Self.positionKey(path))
        return (0..<pageCount).contains(stored) ? stored : 0
    }

    static func positionKey(_ path: String) -> String { "document.page.\(path)" }

    /// The outline entry the current page falls in.
    var currentSection: DocOutlineItem? {
        section(forPage: currentPage)
    }

    func section(forPage page: Int) -> DocOutlineItem? {
        outline.last { ($0.page ?? Int.max) <= page }
    }

    /// The top-level outline entry a page falls in.
    func chapter(forPage page: Int) -> DocOutlineItem? {
        outline.last { $0.level == 0 && ($0.page ?? Int.max) <= page }
    }

    /// The pages of a top-level entry: up to the next top-level entry.
    func pages(of chapter: DocOutlineItem) -> Range<Int> {
        let start = chapter.page ?? 0
        let end = outline.first { $0.level == 0 && $0.index > chapter.index && ($0.page ?? 0) > start }?.page ?? pageCount
        return start..<max(start + 1, min(end, pageCount))
    }

    /// "Chapter 4" for an entry titled "4  Oscillations", else the title itself.
    static func chapterName(_ title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        let number = trimmed.prefix { $0.isNumber }
        guard !number.isEmpty, number.count < trimmed.count,
              trimmed[trimmed.index(trimmed.startIndex, offsetBy: number.count)].isWhitespace else { return trimmed }
        return L10n.tr("Chapter \(String(number))")
    }

    /// "Chapter 4 · Oscillations" for an entry titled "4  Oscillations".
    static func chapterHeading(_ title: String) -> String {
        let name = chapterName(title)
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        guard name != trimmed else { return trimmed }
        let rest = trimmed.drop { $0.isNumber }.trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? name : name + " · " + rest
    }

    /// The page for a typed number or the PDF's own label such as "xii" (DOC-04).
    func pageIndex(for entry: String) -> Int? {
        let entry = entry.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !entry.isEmpty else { return nil }
        if let number = Int(entry), (1...max(1, pageCount)).contains(number) { return number - 1 }
        return (0..<pageCount).first { pdf.page(at: $0)?.label?.caseInsensitiveCompare(entry) == .orderedSame }
    }

    /// The page's own label ("xii", "112"), else its number.
    /// The page's own label ("iv", "112"); plain numbers come in the
    /// in-app language's digits so they match the localized strings.
    func pageLabel(_ page: Int) -> String {
        let label = pdf.page(at: page)?.label ?? String(page + 1)
        return Int(label).map(L10n.number) ?? label
    }

    // MARK: Ink

    func style(for tool: InkTool) -> InkStyle {
        styles[tool] ?? InkStyle(tool: tool, color: InkPalette.pens[0].hex, width: 1.4)
    }

    var activeStyle: InkStyle {
        if case .pen(let tool) = tool { return style(for: tool) }
        return style(for: .ballpoint)
    }

    func setColor(_ hex: String, for tool: InkTool) {
        var style = style(for: tool)
        style.color = hex
        styles[tool] = style
    }

    func setWidth(_ width: Float, for tool: InkTool) {
        var style = style(for: tool)
        style.width = width
        styles[tool] = style
    }

    /// The ink of a PDF page (from 0) or of an inserted page (its key from
    /// `inkKey(inserted:)`, below zero).
    func inkPage(_ page: Int) -> PageBackend? {
        if let open = inkPages[page] { return open }
        let opened: PageBackend?
        if page < 0 {
            opened = insertedKeys.first { $0.value == page }.flatMap { try? backend.openInsertedPage($0.key) }
        } else {
            opened = try? backend.openInkPage(page)
        }
        guard let opened else { return nil }
        inkPages[page] = opened
        return opened
    }

    /// The ink key of an inserted page, for `inkPage`, `commitStroke` and `erase`.
    func inkKey(inserted id: String) -> Int {
        if let key = insertedKeys[id] { return key }
        let key = -(insertedKeys.count + 1)
        insertedKeys[id] = key
        return key
    }

    /// Forgets a deleted inserted page's ink and its undo steps.
    func forgetInsertedInk(_ id: String) {
        guard let key = insertedKeys[id] else { return }
        inkPages[key] = nil
        inkHistory.removeAll { $0 == key }
        redoHistory.removeAll { $0 == key }
        updateUndoState()
    }

    func strokes(onPage page: Int) -> [InkStroke] {
        let strokes = (try? inkPage(page)?.strokes()) ?? []
        if !strokes.isEmpty, page >= 0 { inkedPages.insert(page) }
        return strokes
    }

    func outline(style: InkStyle, points: [InkSample]) -> [Float] {
        library.strokeOutline(style: style, points: points)
    }

    func commitStroke(page: Int, style: InkStyle, points: [InkSample]) -> InkStroke? {
        guard points.count >= 1, let ink = inkPage(page) else { return nil }
        do {
            let stroke = try ink.addStroke(style: style, points: points)
            recordEdit(on: page)
            return stroke
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func erase(page: Int, path: [InkSample]) -> InkPageChange {
        guard let ink = inkPage(page) else { return InkPageChange() }
        let change = (try? ink.eraseStrokes(along: path, radius: eraserRadius)) ?? InkPageChange()
        if !change.isEmpty { recordEdit(on: page) }
        return change
    }

    private func recordEdit(on page: Int) {
        inkHistory.append(page)
        redoHistory.removeAll()
        if page >= 0 { inkedPages.insert(page) }
        updateUndoState()
        scheduleSave()
    }

    /// Unlimited undo per document within the session (DOC-02).
    func undo() {
        guard let page = inkHistory.popLast(), let ink = inkPages[page] else { return updateUndoState() }
        lassoSelection = nil
        _ = try? ink.undo()
        redoHistory.append(page)
        updateUndoState()
        if page < 0 { insertedInkRevision += 1 } else { display?.refreshOverlays(pages: [page]) }
        scheduleSave()
    }

    func redo() {
        guard let page = redoHistory.popLast(), let ink = inkPages[page] else { return updateUndoState() }
        lassoSelection = nil
        _ = try? ink.redo()
        inkHistory.append(page)
        updateUndoState()
        if page < 0 { insertedInkRevision += 1 } else { display?.refreshOverlays(pages: [page]) }
        scheduleSave()
    }

    private func updateUndoState() {
        canUndo = !inkHistory.isEmpty
        canRedo = !redoHistory.isEmpty
    }

    // MARK: Highlights (DOC-03)

    func highlights(onPage page: Int) -> [DocHighlight] {
        highlightsByPage[page] ?? []
    }

    /// Turns the current text selection into one highlight per page; the first one's editor opens (flow 4: one tap on
    /// a color highlights and opens the editor by the words).
    func highlightSelection(color: String, opensEditor: Bool = true) {
        guard let selection = textSelection else { return }
        var first: DocHighlight?
        for part in selection.parts where !part.rects.isEmpty {
            do {
                let quote = allowsCopying ? part.text : ""
                let added = try backend.addHighlight(page: part.page, rects: part.rects, cfi: nil, quote: quote, color: color, note: "")
                if first == nil { first = added }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        finishMarking(selection, opening: opensEditor ? first : nil)
    }

    /// Underline from the selection's More: the line draws and the editor opens with Underline chosen.
    func underlineSelection() {
        guard let selection = textSelection else { return }
        var first: DocHighlight?
        for part in selection.parts where !part.rects.isEmpty {
            do {
                let quote = allowsCopying ? part.text : ""
                let added = try backend.addAnnotation(kind: .underline, page: part.page, rects: part.rects, cfi: nil, quote: quote,
                                                      color: DocMarkStyle.color(for: .underline), note: "")
                if first == nil { first = added }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        finishMarking(selection, opening: first)
    }

    /// The selection is gone and the new mark is on the page; its editor opens where the words were.
    private func finishMarking(_ selection: PDFTextSelection, opening mark: DocHighlight?) {
        let frame = selectionFrame
        textSelection = nil
        display?.clearTextSelection()
        reloadHighlights(pages: Set(selection.parts.map(\.page)))
        guard let mark else { return }
        if let frame { selectionFrame = frame }
        activeHighlight = highlights.first { $0.id == mark.id } ?? mark
    }

    /// Highlights the selection and opens its note.
    func noteOnSelection() {
        guard let selection = textSelection, let part = selection.parts.first(where: { !$0.rects.isEmpty }) else { return }
        let quote = allowsCopying ? part.text : ""
        do {
            let h = try backend.addHighlight(
                page: part.page, rects: part.rects, cfi: nil, quote: quote, color: HighlightPalette.defaultHex, note: ""
            )
            textSelection = nil
            display?.clearTextSelection()
            reloadHighlights(pages: [part.page])
            activeHighlight = h
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Returns whether the change is in the file; on failure `errorMessage` says why.
    @discardableResult
    func update(_ highlight: DocHighlight, color: String? = nil, note: String? = nil) -> Bool {
        do {
            try write(highlight, color: color, note: note)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private func write(_ highlight: DocHighlight, color: String?, note: String?) throws {
        try backend.updateHighlight(id: highlight.id, color: color, note: note, fallback: highlight)
        reloadHighlights(pages: highlight.page.map { [$0] })
        if activeHighlight?.id == highlight.id {
            activeHighlight = highlights.first { $0.id == highlight.id }
        }
    }

    /// Notes typed in the highlight sheet that couldn't be saved: the sheet shows them again (#1224).
    @ObservationIgnored var noteDrafts = HighlightNoteDrafts()

    /// Saves the note typed in the highlight sheet (#1224). "Note saved" shows only once the note is in the file; a
    /// failed save returns its message for the sheet to show, and keeps the note for the next time the sheet opens.
    /// nil: saved, or nothing to save.
    @discardableResult
    func saveNote(_ highlight: DocHighlight, note: String, loaded: String) -> String? {
        guard note != loaded else {
            noteDrafts.clear(highlight.id)
            return nil
        }
        do {
            try write(highlight, color: nil, note: note)
        } catch {
            noteDrafts.keep(note, for: highlight.id)
            return error.localizedDescription
        }
        noteDrafts.clear(highlight.id)
        toast = note.isEmpty ? nil : L10n.tr("Note saved")
        return nil
    }

    func delete(_ highlight: DocHighlight) {
        do {
            try backend.deleteHighlight(id: highlight.id)
            if activeHighlight?.id == highlight.id { activeHighlight = nil }
            reloadHighlights(pages: highlight.page.map { [$0] })
            toast = L10n.tr("Highlight removed")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func reloadHighlights(pages: Set<Int>?) {
        setHighlights((try? backend.highlights()) ?? highlights)
        display?.refreshOverlays(pages: pages)
        scheduleSave()
    }

    /// Copies the selection with a link back to the page (DOC-03), unless copying is forbidden.
    func copySelection() {
        guard let selection = textSelection else { return }
        guard allowsCopying else {
            toast = L10n.tr("This PDF doesn't allow copying text")
            return
        }
        let page = selection.firstPage ?? 0
        let quote = selection.text.split(separator: "\n").map { "> " + $0 }.joined(separator: "\n")
        UIPasteboard.general.items = [[
            "public.utf8-plain-text": selection.text,
            "net.daringfireball.markdown": "\(quote)\n> \(sourceLink(page: page))",
        ]]
        textSelection = nil
        display?.clearTextSelection()
        showCopiedToast(page: page)
    }

    /// The copy toast, held 3 s.
    func showCopiedToast(page: Int) {
        toast = copiedToast(page: page)
        toastSeconds = ReaderToast.copySeconds
    }

    /// "Copied with a link to Mechanics, p. 112".
    func copiedToast(page: Int) -> String {
        L10n.tr("Copied with a link to \(title), p. \(pageLabel(page))")
    }

    /// What Share in the selection's More hands over: the words and where they are from (P4).
    func shareText(for selection: PDFTextSelection) -> String {
        let page = selection.firstPage ?? currentPage
        return ReaderShare.text(quote: selection.text, title: title, page: page, link: sourceLink(page: page))
    }

    /// "Search the book" (Look up, the selection's More): the search panel with these words, over the whole book.
    func searchBook(_ text: String) {
        let query = ReaderShare.searchQuery(text)
        guard !query.isEmpty else { return }
        textSelection = nil
        display?.clearTextSelection()
        searchQuery = query
        search()
        searchRequest += 1
    }

    /// Highlights and notes on this document that hold the words ("My notes" on the Look up card).
    func notesMatching(_ text: String) -> [DocHighlight] {
        let query = ReaderShare.searchQuery(text)
        guard !query.isEmpty else { return [] }
        return highlights.filter { h in
            [h.quote, h.note].contains { $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }

    /// `[[File.pdf#page=N]]`, the link Obsidian opens at that page (Q-DOC-5).
    func sourceLink(page: Int) -> String {
        "[[\(LibraryPath.lastComponent(path))#page=\(page + 1)]]"
    }

    // MARK: Search (DOC-04)

    func search() {
        searchTask?.cancel()
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            searchHits = []
            hitsByPage = [:]
            isSearching = false
            display?.refreshOverlays(pages: nil)
            return
        }
        isSearching = true
        let backend = backend
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let scans = self?.ocrLines()
            let hits = await Task.detached(priority: .userInitiated) { () -> [DocSearchHit] in
                let found = (try? backend.search(query, limit: 500)) ?? []
                // Flow 10: the recognized text of scanned pages.
                let recognized = scans.map { DocumentOCR.hits(query, in: $0()) } ?? []
                return found + recognized.enumerated().map { offset, hit in
                    DocSearchHit(page: hit.page, href: nil, rects: [hit.rect], snippet: ScanSnippet.mark(query, in: hit.snippet),
                                 index: found.count + offset)
                }
            }.value
            guard !Task.isCancelled, let self else { return }
            self.searchHits = hits
            self.hitsByPage = Dictionary(grouping: hits.filter { $0.page != nil }) { $0.page ?? 0 }
            self.isSearching = false
            self.display?.refreshOverlays(pages: nil)
        }
    }

    func clearSearch() {
        searchQuery = ""
        focusedHit = nil
        search()
    }

    func hits(onPage page: Int) -> [DocSearchHit] {
        hitsByPage[page] ?? []
    }

    func show(_ hit: DocSearchHit) {
        guard let page = hit.page else { return }
        if page != currentPage, backPage == nil { backPage = currentPage }
        focusedHit = hit
        display?.go(toPage: page, rect: InkGeometry.union(hit.rects))
        display?.refreshOverlays(pages: [page])
    }

    func show(_ highlight: DocHighlight) {
        guard let page = highlight.page else { return }
        if page != currentPage { backPage = currentPage }
        display?.go(toPage: page, rect: highlight.bounds)
    }

    // MARK: Forms (DOC-15)

    /// A page's fields, or nil when they couldn't be read. A failed read isn't cached, so the next look asks again.
    func readFormFields(onPage page: Int) -> [DocFormField]? {
        if let cached = fieldsByPage[page] { return cached }
        do {
            let fields = try backend.formFields(page)
            fieldsByPage[page] = fields
            lastReadFields[page] = fields
            unreadableFieldPages.remove(page)
            if !fields.isEmpty { hasForm = true }
            return fields
        } catch {
            unreadableFieldPages.insert(page)
            return nil
        }
    }

    func formFields(onPage page: Int) -> [DocFormField] {
        readFormFields(onPage: page) ?? []
    }

    /// The person typed in a field: kept until the core takes it.
    func draftChanged(_ text: String, for field: DocFormField) {
        fieldDrafts[field.id] = FieldDraft(field: field, text: text)
    }

    func fieldDraft(_ fieldID: String) -> String? {
        fieldDrafts[fieldID]?.text
    }

    /// Sends an answer and checks that the core took it: a text answer must read back as typed. Otherwise the text
    /// stays as a draft, with the reason.
    @discardableResult
    func setValue(_ value: String, for field: DocFormField) -> Bool {
        guard !field.readOnly else { return true }
        do {
            try backend.setFormValue(fieldID: field.id, value: value)
            if field.kind == .text {
                let kept = try backend.formFields(field.page).first { $0.id == field.id }?.value
                guard kept == value else { throw FormAnswerError.notKept }
            }
            fieldDrafts[field.id] = nil
            fieldProblems[field.id] = nil
            // Fields that share a name share a value, and radio buttons clear each other.
            let affected = fieldsByPage.filter { $0.value.contains { $0.name == field.name } }.map(\.key)
            for page in affected { fieldsByPage[page] = nil }
            display?.refreshOverlays(pages: Set(affected))
            scheduleSave()
            return true
        } catch {
            if field.kind == .text { fieldDrafts[field.id] = FieldDraft(field: field, text: value) }
            fieldProblems[field.id] = error.localizedDescription
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Ends typing and sends every answer that isn't in the core yet. False when one wasn't taken: its text stays, and
    /// whatever needed it (a share, an export) doesn't go ahead.
    @discardableResult
    func commitFieldDrafts() -> Bool {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        var allTaken = true
        for draft in fieldDrafts.values.sorted(by: { $0.field.id < $1.field.id }) where !setValue(draft.text, for: draft.field) {
            allTaken = false
        }
        // What wasn't taken outlives this reader, so closing or leaving it never loses an answer (kept in memory only).
        if allTaken { FormDrafts.shared.clear(draftKey) } else { FormDrafts.shared.keep(draftKey, fieldDrafts) }
        return allTaken
    }

    /// Where this form's answers that weren't taken are kept: by library and path, so the same form in another library
    /// never gets them.
    var draftKey: String {
        FormDrafts.key(libraryID: library.encryptionLibraryID, path: path, file: library.fileURL(for: path))
    }

    /// The fields a page last showed, for when reading them again fails: shown read-only, never gone.
    func lastFields(onPage page: Int) -> [DocFormField] {
        lastReadFields[page] ?? []
    }

    /// Before Close: typed answers go to the core, and a form is saved now. Nil when it may close; otherwise why not,
    /// and the reader stays open. A PDF without a form closes as before, saved on the way out.
    func prepareClose() -> String? {
        guard commitFieldDrafts() else {
            // The close alert says it; the reader's own error alert would compete with it.
            errorMessage = nil
            return L10n.tr("Some answers in this form aren't saved yet.")
        }
        guard hasForm else { return nil }
        let backend = backend
        var failure: Error?
        queue.sync {
            do { try backend.save() } catch { failure = error }
        }
        if let failure { return L10n.tr("This form couldn't be saved.") + " " + failure.localizedDescription }
        return nil
    }

    /// The answers that weren't taken, as text to copy: each field's name and the typed answer.
    var untakenAnswers: String {
        fieldDrafts.values.sorted { $0.field.id < $1.field.id }.map { "\($0.field.name): \($0.text)" }.joined(separator: "\n")
    }

    // MARK: Margin (DOC-05)

    func margin(_ page: Int) -> CGFloat {
        marginTable.width(page)
    }

    /// Sets or removes (nil) the margin, as a share of each page's width.
    func setMargin(share: Double?, pages: [Int]) {
        for page in pages {
            let width = share.map { DocumentUnits.marginWidth(share: $0, pageWidth: pageWidth(page)) } ?? 0
            do {
                try backend.setMargin(page, width: width)
                marginTable.set(page, width)
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        }
        display?.reloadLayout()
        scheduleSave()
        toast = share == nil ? L10n.tr("Margin removed") : L10n.tr("Margin added")
    }

    /// The margin of a page as a share of its width.
    func marginShare(_ page: Int) -> Double {
        let width = pageWidth(page)
        return width > 0 ? Double(margin(page) / width) : 0
    }

    /// The page edge was let go (Margin A2): a margin of that width on every
    /// page, or none when it was pulled back under a tenth of the page.
    func finishMarginPull(_ share: Double) {
        marginPull = nil
        if let kept = MarginPull.committed(share) {
            UserDefaults.standard.set(kept, forKey: "margin.share")
            setMargin(share: kept, pages: Array(0..<pageCount))
            toast = L10n.tr("Margin added on every page")
        } else if (0..<pageCount).contains(where: { margin($0) > 0 }) {
            setMargin(share: nil, pages: Array(0..<pageCount))
        } else {
            display?.reloadLayout()
        }
    }

    private func pageWidth(_ page: Int) -> CGFloat {
        guard let pdfPage = pdf.page(at: page) else { return Units.a4.width }
        return pageSpace(pdfPage).visibleSize.width
    }

    // MARK: Excerpt (DOC-10)

    /// The PNG of the area at 300 dpi, with the ink on it.
    func excerptImage(_ area: ExcerptArea) -> Data? {
        let scale = DocumentUnits.excerptScale(for: area.rect)
        // The core renders with PDFium; without it, PDFKit draws the same area.
        let base = (try? backend.renderTile(area.page, scale: scale, rect: area.rect)).flatMap { UIImage(data: $0) }
            ?? pdfKitTile(area, scale: scale)
        let strokes = strokes(onPage: area.page)
        let size = CGSize(width: (area.rect.width * scale).rounded(), height: (area.rect.height * scale).rounded())
        guard size.width >= 1, size.height >= 1 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            let ctx = context.cgContext
            UIColor.white.setFill() // ink-content: the paper of a PDF page is white
            ctx.fill(CGRect(origin: .zero, size: size))
            base?.draw(in: CGRect(origin: .zero, size: size))
            ctx.scaleBy(x: scale, y: scale)
            ctx.translateBy(x: -area.rect.minX, y: -area.rect.minY)
            for stroke in strokes.sorted(by: { ($0.style.tool == .highlighter ? 0 : 1) < ($1.style.tool == .highlighter ? 0 : 1) })
            where stroke.bbox.intersects(area.rect) {
                ctx.addPath(InkGeometry.path(outline: stroke.outline))
                let color = InkColor(hex: stroke.style.color) ?? InkColor(red: 0, green: 0, blue: 0)
                ctx.setFillColor(CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha * Double(stroke.opacity)))
                ctx.fillPath(using: .winding)
            }
        }
        return image.pngData()
    }

    /// The area drawn by PDFKit, in document space (top left of the visible page, y down).
    private func pdfKitTile(_ area: ExcerptArea, scale: CGFloat) -> UIImage? {
        guard let page = pdf.page(at: area.page) else { return nil }
        let visible = PageSpace(crop: page.bounds(for: .cropBox), rotation: page.rotation).visibleSize
        let size = CGSize(width: (area.rect.width * scale).rounded(), height: (area.rect.height * scale).rounded())
        guard size.width >= 1, size.height >= 1 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let ctx = context.cgContext
            UIColor.white.setFill() // ink-content: the paper of a PDF page is white
            ctx.fill(CGRect(origin: .zero, size: size))
            ctx.scaleBy(x: scale, y: scale)
            ctx.translateBy(x: -area.rect.minX, y: -area.rect.minY)
            // PDFKit draws y up with the rotation and crop applied.
            ctx.translateBy(x: 0, y: visible.height)
            ctx.scaleBy(x: 1, y: -1)
            page.draw(with: .cropBox, to: ctx)
        }
    }

    /// The text inside the area, when the PDF has a text layer and allows copying.
    func excerptText(_ area: ExcerptArea) -> String {
        guard allowsCopying else { return "" }
        let lines = (try? backend.pageText(area.page)) ?? []
        return lines.filter { line in line.rects.contains { $0.intersects(area.rect) } }
            .map(\.text).joined(separator: "\n")
    }

    /// Sends the excerpt to a note; returns the note's path.
    func sendExcerpt(_ area: ExcerptArea, toNote notePath: String) -> String? {
        guard let png = excerptImage(area) else { return nil }
        do {
            let result = try backend.excerpt(page: area.page, rect: area.rect, png: png, notePath: notePath)
            excerptRevision += 1
            scheduleSave()
            return result
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// `Excerpts - Name.md` next to the PDF, made when needed (DOC-10).
    func collectionNotePath() -> String? {
        let parent = LibraryPath.parent(path)
        let title = L10n.tr("Excerpts - \(LibraryPath.stem(path))")
        let candidate = LibraryPath.join(parent, title + ".md")
        if (try? library.item(candidate)) != nil { return candidate }
        do {
            return try library.createNote(in: parent, title: title).path
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func copyExcerpt(_ area: ExcerptArea) {
        guard let png = excerptImage(area) else { return }
        var item: [String: Any] = ["public.png": png]
        let text = excerptText(area)
        let link = sourceLink(page: area.page)
        item["public.utf8-plain-text"] = text.isEmpty ? link : "\(text)\n\(link)"
        UIPasteboard.general.items = [item]
        toast = L10n.tr("Copied as an image with a link to p. \(area.page + 1)")
    }

    var collectionCandidate: String {
        LibraryPath.join(LibraryPath.parent(path), L10n.tr("Excerpts - \(LibraryPath.stem(path))") + ".md")
    }

    /// The collection note next to the PDF when it exists, without making one.
    func existingCollectionPath() -> String? {
        let candidate = collectionCandidate
        return (try? library.item(candidate)) != nil ? candidate : nil
    }

    /// The excerpts a collection note holds (Margin A4).
    func collection(at notePath: String) -> ExcerptCollection {
        guard let note = try? library.openNote(notePath) else { return ExcerptCollection(entries: []) }
        return ExcerptCollection(markdown: note.text())
    }

    /// "Quote" when the loop caught text, else "Excerpt": the label by the
    /// link in the excerpt menu.
    func excerptLabel(_ area: ExcerptArea) -> String {
        excerptText(area).isEmpty ? L10n.tr("Excerpt") : L10n.tr("Quote")
    }

    // MARK: Lasso (flow 4, Read A1)

    /// Picks the strokes inside a loop on a page.
    func lasso(page: Int, loop: [CGPoint]) {
        guard let ink = inkPage(page) else { return }
        let ids = (try? ink.selectLasso(polygon: PenLoop.polygon(loop))) ?? []
        guard !ids.isEmpty else {
            lassoSelection = nil
            toast = L10n.tr("Nothing of your ink inside the loop. Text is selected with the pen off.")
            return
        }
        let strokes = strokes(onPage: page).filter { ids.contains($0.id) }
        let bounds = strokes.map(\.bbox).reduce(CGRect.null) { $0.union($1) }
        lassoSelection = LassoSelection(page: page, ids: ids, bounds: bounds)
        toast = L10n.tr("\(ids.count) strokes selected. Moving them works as in notebooks.")
    }

    /// Moves the lasso's strokes; returns the change for the page's layer.
    func moveLasso(by offset: CGSize) -> InkPageChange? {
        guard let selection = lassoSelection, offset != .zero, let ink = inkPage(selection.page) else { return nil }
        do {
            let change = try ink.transform(ids: selection.ids, by: CGAffineTransform(translationX: offset.width, y: offset.height))
            recordEdit(on: selection.page)
            let moved = change.added.map(\.id)
            lassoSelection = LassoSelection(
                page: selection.page, ids: moved.isEmpty ? selection.ids : moved,
                bounds: selection.bounds.offsetBy(dx: offset.width, dy: offset.height)
            )
            return change
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// Deletes the lasso's strokes.
    func deleteLasso() -> InkPageChange? {
        guard let selection = lassoSelection, let ink = inkPage(selection.page) else { return nil }
        do {
            let change = try ink.delete(ids: selection.ids)
            recordEdit(on: selection.page)
            lassoSelection = nil
            return change
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    // MARK: Bookmarks (DOC-04, flow 4 Read A1 and Nav A1)

    func reloadBookmarks() {
        bookmarks = backend.bookmarks().filter { $0.page != nil }.sorted { ($0.page ?? 0) < ($1.page ?? 0) }
        bookmarkedPages = Set(bookmarks.compactMap(\.page))
    }

    func isBookmarked(_ page: Int) -> Bool { bookmarkedPages.contains(page) }

    /// Bookmarks the page under its section's title, or removes its bookmark.
    func toggleBookmark(page: Int) {
        do {
            let existing = bookmarks.filter { $0.page == page }
            if existing.isEmpty {
                let title = section(forPage: page).map { $0.title.replacingOccurrences(of: "  ", with: " ") }
                    ?? L10n.tr("Page \(page + 1)")
                try backend.addBookmark(page: page, href: nil, title: title)
                toast = L10n.tr("Bookmarked")
            } else {
                for bookmark in existing { try backend.removeBookmark(id: bookmark.id) }
                toast = L10n.tr("Bookmark removed")
            }
            reloadBookmarks()
            display?.refreshOverlays(pages: [page])
            scheduleSave()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func remove(_ bookmark: DocumentBookmark) {
        do {
            try backend.removeBookmark(id: bookmark.id)
            reloadBookmarks()
            scheduleSave()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Pages menu (flow 4, Nav A2)

    /// The page with its ink as a picture on the clipboard.
    func copyPageImage(_ page: Int) {
        guard let pdfPage = pdf.page(at: page) else { return }
        let size = pageSpace(pdfPage).visibleSize
        let area = ExcerptArea(page: page, rect: CGRect(origin: .zero, size: size))
        guard let png = excerptImage(area) else { return }
        UIPasteboard.general.items = [["public.png": png, "public.utf8-plain-text": sourceLink(page: page)]]
        toast = L10n.tr("Page \(page + 1) copied as an image")
    }

    /// The page alone as a PDF in a temporary folder, for the share sheet. It comes from the same flattened export as the
    /// whole document, so it has the same answers; the reader's own copy of the PDF is never written. Typed answers are
    /// sent first; if one isn't taken, there's no page.
    func exportPage(_ page: Int) -> URL? {
        guard commitFieldDrafts() else { return nil }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            // Protected while the device is locked: the flattened copy holds every answer, even if a crash leaves it.
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                    attributes: [.protectionKey: FileProtectionType.complete])
            // The whole flattened document has every answer: it doesn't stay in the temporary folder, also after an error.
            let whole = dir.appendingPathComponent("whole.pdf")
            defer { try? FileManager.default.removeItem(at: whole) }
            try backend.exportPDF(to: whole.path(percentEncoded: false), flatten: true)
            try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: whole.path(percentEncoded: false))
            let data = try Data(contentsOf: whole)
            guard let exported = PDFDocument(data: data), let pdfPage = exported.page(at: page)?.copy() as? PDFPage else {
                throw FormAnswerError.noPage
            }
            let single = PDFDocument()
            single.insert(pdfPage, at: 0)
            let name = L10n.tr("\(LibraryPath.stem(path)), p. \(page + 1)") + ".pdf"
            let url = dir.appendingPathComponent(name)
            guard single.write(to: url) else { throw FormAnswerError.noPage }
            return url
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    // MARK: Flashcards (flow 4, Mark A1)

    /// Adds `front::back` to `Flashcards/<document>.md`, the deck of this
    /// document, with the link to the page on the next line. Study reads it.
    @discardableResult
    func addFlashcard(front: String, back: String, page: Int) -> Bool {
        do {
            let path = try FlashcardDeck.add(
                library: library, deck: LibraryPath.stem(path),
                front: front, back: back, source: sourceLink(page: page)
            )
            toast = L10n.tr("Card added to \(LibraryPath.stem(path))")
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    // MARK: Saving

    /// Writes the `.md` and the ink a second after the last change.
    func scheduleSave() {
        annotationRevision += 1
        RecentActivity.edited(path)
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    /// Saves on a background queue; called on pause and close too.
    func saveNow() {
        saveTask?.cancel()
        let pages = Array(inkPages.values)
        let backend = backend
        let page = currentPage
        queue.async { [weak self] in
            for page in pages { try? page.save() }
            try? backend.setReadingPage(page)
            do {
                try backend.save()
            } catch {
                // An answer the core took is in the document only once this works: say so.
                let message = error.localizedDescription
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.errorMessage = self.hasForm ? L10n.tr("This form couldn't be saved.") + " " + message : message
                }
            }
        }
    }

    /// Before an export of the whole document: typed answers go to the core and the document is saved. False when an
    /// answer wasn't taken: then nothing may be exported, and the reader says which.
    func prepareExport() -> Bool {
        guard commitFieldDrafts() else { return false }
        saveNow()
        return true
    }

    /// Waits for the writes `saveNow` started, before version history reads them.
    func flushSaves() {
        commitFieldDrafts()
        saveNow()
        queue.sync {}
    }

    /// True when the document keeps versions of its annotations and ink (the core does).
    var hasHistory: Bool { backend.history != nil }

    /// Like `saveNow`, and puts the reading position in `File.pdf.md`; when the reader closes. `sendingAnswers`
    /// false: Close anyway, after Close already sent them and one wasn't taken; it stays kept, and nothing is said.
    func closeNow(sendingAnswers: Bool = true) {
        // An answer still being typed goes to the core first; one it doesn't take stays and is said.
        if sendingAnswers { commitFieldDrafts() }
        // The page on screen right now, before the close animation moves anything.
        if let page = display?.visiblePageIndex() { pageDidChange(to: page) }
        isClosing = true
        saveTask?.cancel()
        let pages = Array(inkPages.values)
        let backend = backend
        let page = currentPage
        queue.async {
            for page in pages { try? page.save() }
            try? backend.setReadingPage(page)
            try? backend.close()
        }
    }

    /// Picks up strokes, highlights and values another device changed (M2b sync).
    func pullRemoteChanges() {
        for ink in inkPages.values { _ = ink.takeRemoteChange() }
        insertedInkRevision += 1
        setHighlights((try? backend.highlights()) ?? highlights)
        ownOutline = backend.ownOutline()
        readingOrder = backend.readingOrder()
        reloadBookmarks()
        fieldsByPage = [:]
        display?.refreshOverlays(pages: nil)
    }
}

/// Margin widths by page index, safe to read from any thread.
final class MarginTable: @unchecked Sendable {
    private let lock = NSLock()
    private var widths: [Int: CGFloat] = [:]
    /// Each page object's index. PDFKit answers `index(for:)` with 0 for
    /// every page while it lays a document out again, which left all pages
    /// but the first without their margin after "All pages".
    private var indexes: [ObjectIdentifier: Int] = [:]

    func index(of page: ObjectIdentifier) -> Int? {
        lock.lock()
        defer { lock.unlock() }
        return indexes[page]
    }

    func setIndexes(_ all: [ObjectIdentifier: Int]) {
        lock.lock()
        indexes = all
        lock.unlock()
    }

    func width(_ page: Int) -> CGFloat {
        lock.lock()
        defer { lock.unlock() }
        return widths[page] ?? 0
    }

    func set(_ page: Int, _ width: CGFloat) {
        lock.lock()
        widths[page] = width > 0 ? width : nil
        lock.unlock()
    }

    func replace(_ all: [Int: CGFloat]) {
        lock.lock()
        widths = all
        lock.unlock()
    }
}

/// A PDFKit page whose box grows by the extra margin on its visible right (DOC-05).
/// The PDF file itself never changes; the margin exists only in the view.
final class MarginPDFPage: PDFPage {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var tables: [ObjectIdentifier: MarginTable] = [:]
    nonisolated(unsafe) static var paperColor = UIColor.white // ink-content: the margin's paper, as the PDF page
    nonisolated(unsafe) static var lineColor = UIColor(white: 0.85, alpha: 1) // ink-content: the faint line where the page meets its margin

    /// Connects a document to the margins its pages read.
    static func register(_ table: MarginTable, for document: PDFDocument) {
        var indexes: [ObjectIdentifier: Int] = [:]
        for index in 0..<document.pageCount {
            if let page = document.page(at: index) { indexes[ObjectIdentifier(page)] = index }
        }
        table.setIndexes(indexes)
        lock.lock()
        tables[ObjectIdentifier(document)] = table
        lock.unlock()
    }

    static func unregister(_ document: PDFDocument) {
        let pages = (0..<document.pageCount).compactMap { document.page(at: $0) }.map(ObjectIdentifier.init)
        lock.lock()
        tables[ObjectIdentifier(document)] = nil
        for page in pages { widenings[page] = nil }
        lock.unlock()
    }

    /// Per page: its own boxes before a margin was added, and the margin
    /// its boxes were last widened by. Static, because PDFKit makes these
    /// pages without running Swift's initializers for stored properties.
    private struct Widening {
        var boxes: [Int: CGRect] = [:]
        var margin: CGFloat = 0
    }
    nonisolated(unsafe) private static var widenings: [ObjectIdentifier: Widening] = [:]

    var originalCrop: CGRect { original(.cropBox) }

    private func original(_ box: PDFDisplayBox) -> CGRect {
        Self.lock.lock()
        let saved = Self.widenings[ObjectIdentifier(self)]?.boxes[box.rawValue]
        Self.lock.unlock()
        return saved ?? super.bounds(for: box)
    }

    private var isRotated: Bool { ((rotation % 360) + 360) % 360 != 0 }

    private var margin: CGFloat {
        guard let document else { return 0 }
        Self.lock.lock()
        let table = Self.tables[ObjectIdentifier(document)]
        Self.lock.unlock()
        guard let table else { return 0 }
        if let index = table.index(of: ObjectIdentifier(self)) { return table.width(index) }
        // While PDFKit is still setting pages up, `index(for:)` answers 0 for
        // other pages too, which gave them the first page's margin.
        let index = document.index(for: self)
        guard index != NSNotFound, document.page(at: index) === self else { return 0 }
        return table.width(index)
    }

    /// `rect` grown by `m` on the side that shows on the right.
    static func widened(_ rect: CGRect, by m: CGFloat, rotation: Int) -> CGRect {
        guard m > 0 else { return rect }
        var r = rect
        switch ((rotation % 360) + 360) % 360 {
        case 90: r.size.height += m
        case 180: r.origin.x -= m; r.size.width += m
        case 270: r.origin.y -= m; r.size.height += m
        default: r.size.width += m
        }
        return r
    }

    override func bounds(for box: PDFDisplayBox) -> CGRect {
        // A rotated page's boxes are widened in place (see applyMargin);
        // PDFKit lays rotated pages out from those, not from this method.
        if isRotated { return super.bounds(for: box) }
        return Self.widened(super.bounds(for: box), by: margin, rotation: rotation)
    }

    /// For rotated pages PDFKit sizes the page from its own boxes and
    /// ignores `bounds(for:)` (item 10: the page did not get wider, and the
    /// margin was painted across the top). So the boxes themselves are
    /// widened, in memory only; the file never changes.
    func applyMargin() {
        guard isRotated else { return }
        let m = margin
        let id = ObjectIdentifier(self)
        Self.lock.lock()
        let applied = Self.widenings[id]?.margin ?? 0
        Self.lock.unlock()
        guard m != applied else { return }
        for box in [PDFDisplayBox.mediaBox, .cropBox] {
            let base = original(box)
            Self.lock.lock()
            Self.widenings[id, default: Widening()].boxes[box.rawValue] = base
            Self.lock.unlock()
            super.setBounds(Self.widened(base, by: m, rotation: rotation), for: box)
        }
        Self.lock.lock()
        Self.widenings[id, default: Widening()].margin = m
        Self.lock.unlock()
    }

    /// Widens the boxes of the document's rotated pages for their margins.
    static func applyMargins(in document: PDFDocument) {
        for index in 0..<document.pageCount {
            (document.page(at: index) as? MarginPDFPage)?.applyMargin()
        }
    }

    override func draw(with box: PDFDisplayBox, to context: CGContext) {
        super.draw(with: box, to: context)
        let m = margin
        guard m > 0 else { return }
        let space = PageSpace(crop: originalCrop, rotation: rotation)
        context.saveGState()
        context.concatenate(Self.visibleToContext(space: space))
        Self.drawMargin(width: m, pageSize: space.visibleSize, in: context)
        context.restoreGState()
    }

    /// Maps visible coordinates (y down, origin at the visible top left of
    /// the page) into the space PDFKit hands to `draw(with:to:)` after the
    /// page itself is drawn. For an unrotated page that is page space; for a
    /// rotated page PDFKit has already turned the context, so it is the
    /// visible page with y up (item 10: drawing in page space there put the
    /// margin across the top, with its lines turned by 90°).
    static func visibleToContext(space: PageSpace) -> CGAffineTransform {
        if space.rotation == 0 {
            let o = space.toPage(CGPoint.zero), x1 = space.toPage(CGPoint(x: 1, y: 0)), y1 = space.toPage(CGPoint(x: 0, y: 1))
            return CGAffineTransform(a: x1.x - o.x, b: x1.y - o.y, c: y1.x - o.x, d: y1.y - o.y, tx: o.x, ty: o.y)
        }
        // Flip y within the visible page height.
        return CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: space.visibleSize.height)
    }

    /// The paper of the margin right of the page and the page edge, in
    /// visible coordinates (y down): horizontal lines, as on screen.
    static func drawMargin(width m: CGFloat, pageSize size: CGSize, in context: CGContext) {
        let area = CGRect(x: size.width, y: 0, width: m, height: size.height)
        context.saveGState()
        context.setFillColor(paperColor.cgColor)
        context.fill(area)
        context.translateBy(x: area.minX, y: 0)
        PaperTemplate.draw("lined", in: context, size: area.size, line: lineColor.cgColor)
        context.restoreGState()
        // The page edge.
        context.setStrokeColor(lineColor.cgColor)
        context.setLineWidth(0.75)
        context.move(to: CGPoint(x: size.width, y: 0))
        context.addLine(to: CGPoint(x: size.width, y: size.height))
        context.strokePath()
    }
}

/// Makes the document create MarginPDFPage objects.
final class MarginDocumentDelegate: NSObject, PDFDocumentDelegate {
    func classForPage() -> AnyClass {
        MarginPDFPage.self
    }
}

/// A deck file in the library's `Flashcards` folder, as the study screens
/// read it: the deck tag on the first line, then one `front::back` per card.
enum FlashcardDeck {
    static let folder = "Flashcards"

    /// Appends a card and returns the deck file's path.
    static func add(library: LibraryBackend, deck: String, front: String, back: String, source: String) throws -> String {
        let clean = { (text: String) in
            text.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "::", with: ":")
                .trimmingCharacters(in: .whitespaces)
        }
        if (try? library.item(folder)) == nil {
            _ = try library.createFolder(in: "", name: folder)
        }
        let file = LibraryPath.join(folder, deck + ".md")
        let path: String
        let isNew: Bool
        if (try? library.item(file)) != nil {
            path = file
            isNew = false
        } else {
            path = try library.createNote(in: folder, title: deck).path
            isNew = true
        }
        let note = try library.openNote(path)
        let text = note.text()
        var add = ""
        if isNew || text.isEmpty {
            add += tag(for: deck) + "\n\n"
        } else if !text.hasSuffix("\n") {
            add += "\n"
        }
        add += "\(clean(front))::\(clean(back))\n\(source)\n\n"
        if isNew {
            try note.setText(add)
        } else {
            try note.replace(start: (text as NSString).length, length: 0, with: add)
        }
        try note.save()
        return path
    }

    /// `#flashcards/Deck-name`: spaces become dashes, other marks are dropped.
    static func tag(for deck: String) -> String {
        let part = String(deck.map { $0.isWhitespace ? "-" : $0 }.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
        return part.isEmpty ? "#flashcards" : "#flashcards/\(part)"
    }
}

/// An answer typed in a form field that the core hasn't taken yet.
struct FieldDraft: Equatable {
    let field: DocFormField
    let text: String
}

enum FormAnswerError: LocalizedError {
    /// The core took the answer, but it doesn't read back as typed.
    case notKept
    case noPage
    /// An answer still being typed wasn't taken, so the share has nothing to send.
    case notTaken

    var errorDescription: String? {
        switch self {
        case .notKept: L10n.tr("This answer wasn't kept as typed. It's still in the field.")
        case .notTaken: L10n.tr("Some answers in this form aren't saved yet.")
        case .noPage: L10n.tr("This page couldn't be exported.")
        }
    }
}

/// Answers typed in a form that the core didn't take, by library and document, kept when its reader closes or goes away so they come
/// back the next time it opens. In memory only: never written, synced or logged; gone when the app ends.
final class FormDrafts: @unchecked Sendable {
    static let shared = FormDrafts()

    /// One form in one library: the library's id, where it is on this device (the form's own file, so two copies of
    /// one library are two keys), and the form's path. The same path in another library, or another copy, is another key.
    static func key(libraryID: String, path: String, file: URL? = nil) -> String {
        [libraryID, file?.path(percentEncoded: false) ?? "", path].joined(separator: "\u{0}")
    }

    private let lock = NSLock()
    private var byKey: [String: [String: FieldDraft]] = [:]

    func keep(_ key: String, _ drafts: [String: FieldDraft]) {
        lock.lock()
        defer { lock.unlock() }
        byKey[key] = drafts.isEmpty ? nil : drafts
    }

    func take(_ key: String) -> [String: FieldDraft] {
        lock.lock()
        defer { lock.unlock() }
        return byKey[key] ?? [:]
    }

    func clear(_ key: String) {
        lock.lock()
        defer { lock.unlock() }
        byKey[key] = nil
    }
}

/// Notes typed in a highlight sheet that couldn't be saved, by highlight id, so closing the sheet never loses one
/// (#1224). In memory only, for as long as the reader is open.
struct HighlightNoteDrafts {
    private var notes: [String: String] = [:]

    func note(for highlightID: String) -> String? { notes[highlightID] }
    mutating func keep(_ note: String, for highlightID: String) { notes[highlightID] = note }
    mutating func clear(_ highlightID: String) { notes[highlightID] = nil }
}
