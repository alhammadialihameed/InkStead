// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation
import UIKit

// The stub's documents (M3), for builds without the core and for the unit
// tests. Every PDF is a fake three-page document with blank A4 pages; ink,
// highlights, margins, form values and the reading position live in memory
// per path, so reopening a document keeps them for the run of the app.

/// What the stub remembers about one document between opens.
private final class StubDocumentState {
    var highlights: [DocHighlight] = []
    var bookmarks: [DocumentBookmark] = []
    var ownOutline: [DocOwnOutlineEntry] = []
    /// Pages inserted after a PDF page, in order, by their ink page id.
    var inserted: [(after: Int, id: String)] = []
    var margins: [Int: CGFloat] = [:]
    var formValues: [String: String] = [:]
    /// For tests: made-up fields by page, and reads or writes of them that fail.
    var formFields: [Int: [DocFormField]] = [:]
    var formReadFails = false
    var formWriteFails = false
    /// For tests: the stored answer isn't what was sent, as a field that changes what it's given.
    var formWriteChanges = false
    /// For tests: the calls in order ("set <id>", "export").
    var formCalls: [String] = []
    var position: EpubPosition?
    var readingPage: Int?
    /// One notebook page per PDF page, as ink layers.
    let ink = StubNotebookBackend(id: newID("doc"), title: "ink")
    var inkPages: [Int: String] = [:]
}

private enum StubDocumentStore {
    static var states: [String: StubDocumentState] = [:]

    static func state(for path: String) -> StubDocumentState {
        locked {
            if let state = states[path] { return state }
            let state = StubDocumentState()
            states[path] = state
            return state
        }
    }
}

/// The fake PDF of the stub: blank pages, so the reader has something to show.
enum StubPDF {
    static let pageCount = 3

    /// A blank A4 PDF with `pageCount` pages.
    static func blankDocument() -> Data {
        let bounds = CGRect(origin: .zero, size: Units.a4)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)
        return renderer.pdfData { context in
            for _ in 0..<pageCount {
                context.beginPage()
                UIColor.white.setFill() // ink-content: the white paper of a blank PDF page
                context.fill(bounds)
            }
        }
    }

    /// A white PNG of a page at `scale` pixels per point.
    static func blankPNG(size: CGSize, scale: CGFloat) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(0.1, min(scale, 4))
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill() // ink-content: the white paper of a blank page image
            context.fill(CGRect(origin: .zero, size: size))
        }
        return image.pngData() ?? Data()
    }
}

extension StubLibraryBackend: DocumentLibrary {
    func openPdfWithPassword(path: String, password: String?) throws -> DocumentBackend {
        guard password != nil else { throw PDFPasswordError.cancelled }
        return try openDocument(path)
    }

    func openDocument(_ path: String) throws -> DocumentBackend {
        guard let kind = DocumentKind(fileName: path) else { throw StubError.invalid(path) }
        _ = try item(path)
        return StubDocumentBackend(library: self, path: path, kind: kind)
    }

    // DOC-16: the stub fetches nothing; the core's tests cover saved pages.
    func saveWebNote(url: String, into parent: String) throws -> WebNoteResult {
        throw StubError.invalid("network: this build of the core does not fetch web pages")
    }

    func mergeWebNote(_ path: String) throws -> WebNoteMerge {
        throw StubError.invalid("network: this build of the core does not fetch web pages")
    }

    func queueWebPage(url: String, into parent: String) throws {}

    func savePendingWebPages() throws -> [WebNoteResult] { [] }

    func importWebPage(url: String, html: String, into parent: String) throws -> LibraryEntry {
        // The stub can't lay out HTML; it saves the fake PDF under the page's title.
        let title = WebPageTitle.from(html: html) ?? URL(string: url)?.host() ?? "Web page"
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(WebPageTitle.fileName(for: title) + ".pdf")
        try StubPDF.blankDocument().write(to: temp)
        defer { try? FileManager.default.removeItem(at: temp) }
        return try importFile(at: temp.path(percentEncoded: false), into: parent)
    }

    func epubCover(_ path: String) -> Data? { nil }

    func setDocumentMeta(_ path: String, _ meta: [DocumentMeta.Field]) throws {
        _ = try item(path)
        locked { syncState.documentMeta[path, default: [:]].merge(meta.map { ($0.key, $0.value) }) { $1 } }
    }
}

final class StubDocumentBackend: DocumentBackend {
    private weak var library: StubLibraryBackend?
    let path: String
    private let documentKind: DocumentKind
    private let state: StubDocumentState
    /// Tests: every highlight update fails, as a full disk or a file another app holds would.
    var failsHighlightUpdates = false

    init(library: StubLibraryBackend, path: String, kind: DocumentKind) {
        self.library = library
        self.path = path
        documentKind = kind
        state = StubDocumentStore.state(for: path)
    }

    func kind() -> DocumentKind { documentKind }

    func title() -> String { LibraryPath.stem(path) }

    func pageCount() -> Int { documentKind == .pdf ? StubPDF.pageCount : 0 }

    func pageSize(_ page: Int) -> CGSize { Units.a4 }

    func outline() throws -> [DocOutlineItem] {
        guard documentKind == .pdf else { return [] }
        return (0..<StubPDF.pageCount).map {
            DocOutlineItem(index: $0, title: L10n.tr("Page \($0 + 1)"), level: 0, page: $0, href: nil)
        }
    }

    func pageText(_ page: Int) throws -> [DocTextLine] { [] }

    func search(_ query: String, limit: Int) throws -> [DocSearchHit] {
        // The blank pages have no text; the stub finds the query in highlight notes.
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return [] }
        let found = locked { state.highlights.filter { $0.note.lowercased().contains(needle) || $0.quote.lowercased().contains(needle) } }
        return found.prefix(max(0, limit)).enumerated().map { index, h in
            DocSearchHit(page: h.page, href: nil, rects: h.rects, snippet: "\u{2}\(h.note.isEmpty ? h.quote : h.note)\u{3}", index: index)
        }
    }

    func renderPage(_ page: Int, scale: CGFloat) throws -> Data {
        StubPDF.blankPNG(size: Units.a4, scale: scale)
    }

    func renderTile(_ page: Int, scale: CGFloat, rect: CGRect) throws -> Data {
        StubPDF.blankPNG(size: rect.size, scale: scale)
    }

    func openInkPage(_ page: Int) throws -> PageBackend {
        try locked {
            guard (0..<pageCount()).contains(page) else { throw StubError.notFound("page \(page)") }
            if let id = state.inkPages[page] { return try state.ink.openPage(id: id) }
            let info = try state.ink.addPage(at: Int.max, template: "blank")
            state.inkPages[page] = info.id
            return try state.ink.openPage(id: info.id)
        }
    }

    func margin(_ page: Int) -> CGFloat {
        locked { state.margins[page] ?? 0 }
    }

    func setMargin(_ page: Int, width: CGFloat) throws {
        locked { state.margins[page] = width > 0 ? min(width, 2000) : nil }
    }

    func highlights() throws -> [DocHighlight] {
        locked { state.highlights }
    }

    func addHighlight(page: Int?, rects: [CGRect], cfi: String?, quote: String, color: String, note: String) throws -> DocHighlight {
        let highlight = DocHighlight(
            id: String(newID("h").suffix(6)).lowercased(), page: page, rects: rects, cfi: cfi, quote: quote,
            color: color, note: note, createdMs: nowMs()
        )
        locked { state.highlights.append(highlight) }
        return highlight
    }

    func addAnnotation(kind: DocMarkKind, page: Int?, rects: [CGRect], cfi: String?, quote: String, color: String,
                       note: String) throws -> DocHighlight {
        var mark = try addHighlight(page: page, rects: rects, cfi: cfi, quote: quote, color: color, note: note)
        mark.kind = kind
        let stored = mark
        locked {
            if let index = state.highlights.firstIndex(where: { $0.id == stored.id }) { state.highlights[index] = stored }
        }
        return mark
    }

    func ownOutline() -> [DocOwnOutlineEntry] {
        locked { state.ownOutline.sorted { ($0.page ?? 0, $0.createdMs, $0.id) < ($1.page ?? 0, $1.createdMs, $1.id) } }
    }

    func setOwnOutlineEntry(id: String?, title: String, level: Int, page: Int?, href: String?) throws -> String {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw StubError.invalid("a heading needs a title") }
        return try locked {
            if let id {
                guard let index = state.ownOutline.firstIndex(where: { $0.id == id }) else { throw StubError.notFound(id) }
                state.ownOutline[index].title = clean
                state.ownOutline[index].level = min(max(level, 1), 6)
                state.ownOutline[index].page = page
                state.ownOutline[index].href = href
                return id
            }
            let entry = DocOwnOutlineEntry(id: "o" + String(newID("o").suffix(6)).lowercased(), title: clean,
                                           level: min(max(level, 1), 6), page: page, href: href, createdMs: nowMs())
            state.ownOutline.append(entry)
            return entry.id
        }
    }

    func removeOwnOutlineEntry(id: String) throws {
        try locked {
            guard state.ownOutline.contains(where: { $0.id == id }) else { throw StubError.notFound(id) }
            state.ownOutline.removeAll { $0.id == id }
        }
    }

    func insertPageAfter(_ page: Int, paper: String) throws -> String {
        guard page >= 0, page < pageCount() else { throw StubError.invalid("no page \(page)") }
        // A page of the ink notebook, with the paper; after the pages
        // already inserted there, as in the core.
        let id = try locked { try state.ink.addPage(at: Int.max, template: paper).id }
        locked { state.inserted.append((page, id)) }
        return id
    }

    func openInsertedPage(_ inkPage: String) throws -> PageBackend {
        try locked {
            guard state.inserted.contains(where: { $0.id == inkPage }) else {
                throw StubError.invalid("\(inkPage) is not an inserted page")
            }
            return try state.ink.openPage(id: inkPage)
        }
    }

    func setHighlightKind(id: String, kind: DocMarkKind) throws {
        try locked {
            guard let index = state.highlights.firstIndex(where: { $0.id == id }) else { throw StubError.notFound(id) }
            guard state.highlights[index].kind != .note, kind != .note else { return }
            state.highlights[index].kind = kind
        }
    }

    func readingOrder() -> [DocReadingPage] {
        let inserted = locked { state.inserted }
        return (0..<pageCount()).flatMap { page in
            [DocReadingPage(pdfPage: page, inkPage: nil)]
                + inserted.filter { $0.after == page }.map { DocReadingPage(pdfPage: nil, inkPage: $0.id) }
        }
    }

    func deleteInsertedPage(_ inkPage: String) throws {
        try locked {
            guard state.inserted.contains(where: { $0.id == inkPage }) else { throw StubError.invalid("\(inkPage) is not an inserted page") }
            state.inserted.removeAll { $0.id == inkPage }
            try? state.ink.deletePage(id: inkPage)
        }
    }

    func updateHighlight(id: String, color: String, note: String) throws {
        if failsHighlightUpdates { throw StubError.invalid("the file could not be written") }
        try locked {
            guard let index = state.highlights.firstIndex(where: { $0.id == id }) else { throw StubError.notFound(id) }
            state.highlights[index].color = color
            state.highlights[index].note = note
        }
    }

    func deleteHighlight(id: String) throws {
        locked { state.highlights.removeAll { $0.id == id } }
    }

    func bookmarks() -> [DocumentBookmark] {
        locked { state.bookmarks }
    }

    func addBookmark(page: Int?, href: String?, title: String) throws -> String {
        let bookmark = DocumentBookmark(
            id: String(newID("b").suffix(6)).lowercased(), page: page, href: href, title: title, createdMs: nowMs()
        )
        locked { state.bookmarks.append(bookmark) }
        return bookmark.id
    }

    func removeBookmark(id: String) throws {
        locked { state.bookmarks.removeAll { $0.id == id } }
    }

    func formFields(_ page: Int) throws -> [DocFormField] {
        try locked {
            if state.formReadFails { throw StubError.notFound("form") }
            return (state.formFields[page] ?? []).map { field in
                var field = field
                if let value = state.formValues[field.id] { field.value = value }
                return field
            }
        }
    }

    func setFormValue(fieldID: String, value: String) throws {
        try locked {
            if state.formWriteFails { throw StubError.notFound(fieldID) }
            state.formValues[fieldID] = state.formWriteChanges ? value + " (changed)" : value
            state.formCalls.append("set " + fieldID)
        }
    }

    func exportPDF(to destination: String, flatten: Bool) throws {
        locked { state.formCalls.append("export") }
        try StubPDF.blankDocument().write(to: URL(fileURLWithPath: destination))
    }

    /// For tests: made-up form fields, and failures.
    func setUpForm(fields: [Int: [DocFormField]], readFails: Bool = false, writeFails: Bool = false, writeChanges: Bool = false) {
        locked {
            state.formFields = fields
            state.formReadFails = readFails
            state.formWriteFails = writeFails
            state.formWriteChanges = writeChanges
        }
    }

    /// For tests: what was set and exported, in order, and the stored values.
    var formCalls: [String] { locked { state.formCalls } }
    var storedFormValues: [String: String] { locked { state.formValues } }

    func excerpt(page: Int, rect: CGRect, png: Data, notePath: String) throws -> String {
        guard let library else { throw StubError.notFound(notePath) }
        let note = try library.openNote(notePath)
        let name = LibraryPath.lastComponent(path)
        let image = "_excerpts/\(LibraryPath.stem(path))-p\(page + 1)-\(newID("x").suffix(6).lowercased()).png"
        var text = note.text()
        if !text.isEmpty, !text.hasSuffix("\n") { text += "\n" }
        text += "\n![[\(image)]]\n> Source: [[\(name)#page=\(page + 1)|\(LibraryPath.stem(path)), p. \(page + 1)]]\n"
        try note.setText(text)
        try note.save()
        return notePath
    }

    func epubPosition() -> EpubPosition? {
        locked { state.position }
    }

    func setEpubPosition(_ position: EpubPosition) throws {
        locked { state.position = position }
    }

    func epubTOC() throws -> [DocOutlineItem] { [] }

    func epubResource(_ href: String) throws -> Data {
        throw StubError.notFound(href)
    }

    func readingPage() -> Int? {
        locked { state.readingPage }
    }

    func setReadingPage(_ page: Int) throws {
        locked { state.readingPage = page }
    }

    /// Tests: every save of the document fails, as a full disk would.
    var failsSaves = false

    func save() throws {
        if failsSaves { throw StubError.invalid("the document could not be written") }
    }

    func close() throws {}
}

/// File names for saved web pages.
enum WebPageTitle {
    /// The text of the first `<title>` element.
    static func from(html: String) -> String? {
        guard let start = html.range(of: "<title", options: .caseInsensitive),
              let close = html[start.upperBound...].range(of: ">"),
              let end = html[close.upperBound...].range(of: "</title>", options: .caseInsensitive) else { return nil }
        let raw = html[close.upperBound..<end.lowerBound]
        let title = raw
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? nil : title
    }

    /// A safe file stem: no slashes or colons, at most 120 characters.
    static func fileName(for title: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:?*\"<>|\n\r\t")
        let cleaned = title.components(separatedBy: forbidden).joined(separator: " ")
            .split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        let stem = String(cleaned.prefix(120)).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return stem.isEmpty ? "Web page" : stem
    }
}
