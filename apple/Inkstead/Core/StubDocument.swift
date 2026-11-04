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
    var margins: [Int: CGFloat] = [:]
    var formValues: [String: String] = [:]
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
                UIColor.white.setFill()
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
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        return image.pngData() ?? Data()
    }
}

extension StubLibraryBackend: DocumentLibrary {
    func openDocument(_ path: String) throws -> DocumentBackend {
        guard let kind = DocumentKind(fileName: path) else { throw StubError.invalid(path) }
        _ = try item(path)
        return StubDocumentBackend(library: self, path: path, kind: kind)
    }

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

    func updateHighlight(id: String, color: String, note: String) throws {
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

    func formFields(_ page: Int) throws -> [DocFormField] { [] }

    func setFormValue(fieldID: String, value: String) throws {
        locked { state.formValues[fieldID] = value }
    }

    func exportPDF(to destination: String, flatten: Bool) throws {
        try StubPDF.blankDocument().write(to: URL(fileURLWithPath: destination))
    }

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

    func save() throws {}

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
