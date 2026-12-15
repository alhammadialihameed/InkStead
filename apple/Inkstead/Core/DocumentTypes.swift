// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// App-side types for the PDF and EPUB API of the core (M3). They mirror the
// UniFFI records (DocKind, DocSize, OutlineEntry, DocRect, Highlight, TextRun,
// DocHit, FieldKind, FormField, EpubLocation) under their own names, like
// InkTypes.swift does for ink. Only CoreDocumentAdapter.swift converts.
//
// Pages are 0-based in every call and record. Rectangles are PDF points with
// the origin at the top left of the visible page (CropBox after /Rotate) and
// y pointing down, the same space as the ink on a PDF page (DOC-02).

enum DocumentKind: String, Hashable {
    case pdf, epub

    /// The kind for a file name, from its extension; nil for other files.
    init?(fileName: String) {
        let name = LibraryPath.lastComponent(fileName)
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return nil }
        switch name[name.index(after: dot)...].lowercased() {
        case "pdf": self = .pdf
        case "epub": self = .epub
        default: return nil
        }
    }
}

/// One entry of a PDF outline or an EPUB table of contents.
struct DocOutlineItem: Identifiable, Hashable {
    /// Position in the flattened list.
    var index: Int
    var title: String
    /// 0 for the top level.
    var level: Int
    /// PDF: the target page, nil for a broken entry.
    var page: Int?
    /// EPUB: the chapter href, relative to the publication root, maybe with a #fragment.
    var href: String?

    var id: Int { index }
}

/// How a marked passage is drawn (flow 4, Mark A1): the core's annotation
/// kinds.
enum DocMarkKind: String, Hashable, CaseIterable {
    case highlight, underline, strikethrough, note
}

/// A text highlight on a PDF page (rects) or in an EPUB (cfi).
struct DocHighlight: Identifiable, Hashable {
    var id: String
    var page: Int?
    var rects: [CGRect]
    var cfi: String?
    var quote: String
    /// `#RRGGBBAA`.
    var color: String
    var note: String
    var createdMs: Int64
    /// Highlight, underline, strikethrough or a standalone note.
    var kind: DocMarkKind = .highlight

    /// The area to hit test and scroll to.
    var bounds: CGRect { InkGeometry.union(rects) }
}

/// A bookmark at a PDF page or an EPUB href (DOC-04), kept in `File.pdf.md`.
struct DocumentBookmark: Identifiable, Hashable {
    var id: String
    /// PDF: the page, from 0.
    var page: Int?
    /// EPUB: the chapter href.
    var href: String?
    var title: String
    var createdMs: Int64
}

/// A heading of the reader's own outline ("Your outline", flow 4 Nav A1),
/// beside the book's contents; it syncs with the file.
struct DocOwnOutlineEntry: Identifiable, Hashable {
    var id: String
    var title: String
    /// 1 for a top heading, up to 6.
    var level: Int
    /// PDF: the page, from 0.
    var page: Int?
    /// EPUB: the chapter href.
    var href: String?
    var createdMs: Int64
}

/// A page in reading order: a PDF page, or a page inserted after one
/// ("Insert page after", flow 4 Nav A2). An inserted page lives only in the
/// companion notebook; the PDF file stays the same.
struct DocReadingPage: Hashable {
    /// The PDF page, from 0; nil for an inserted page.
    var pdfPage: Int?
    /// Its ink page id, when it has one (always for an inserted page).
    var inkPage: String?

    var isInserted: Bool { pdfPage == nil }
}

/// One line of text in reading order, with a rectangle per character run.
struct DocTextLine: Hashable {
    var text: String
    var rects: [CGRect]
}

/// One search hit. The snippet wraps the match in U+0002 ... U+0003.
struct DocSearchHit: Identifiable, Hashable {
    var page: Int?
    var href: String?
    var rects: [CGRect]
    var snippet: String
    /// Position in the result list.
    var index: Int

    var id: Int { index }
}

enum DocFieldKind: String, Hashable {
    case text, checkbox, radio
}

/// A fillable AcroForm field (DOC-15).
struct DocFormField: Identifiable, Hashable {
    var id: String
    /// The fully qualified field name; fields that share it share a value.
    var name: String
    var kind: DocFieldKind
    var page: Int
    var rect: CGRect
    /// Text, "true"/"false" for a checkbox, the export value of the chosen button for a radio.
    var value: String
    /// Radio: this button's export value first, then the others in its group.
    var options: [String]
    var readOnly: Bool

    var isChecked: Bool {
        switch kind {
        case .checkbox: value == "true"
        case .radio: !value.isEmpty && value == options.first
        case .text: false
        }
    }
}

/// A reading position in an EPUB.
struct EpubPosition: Hashable {
    /// The chapter, relative to the publication root.
    var href: String
    /// An EPUB CFI, or a Readium locator as JSON when no CFI is known.
    var cfi: String
    /// 0...1 in the whole book.
    var progression: Double
}

/// What "Save as note" made (DOC-16).
struct WebNoteResult: Equatable {
    var path: String
    var title: String
    /// Only what an anonymous visitor sees was saved (login or paywall).
    var partial: Bool
    var pictures: UInt32
    var missingPictures: UInt32
}

/// "Update the note" (DOC-16): the note's text with the page's changes
/// merged in, to apply with `NoteBackend.setTextInParts`.
struct WebNoteMerge: Equatable {
    var text: String
    /// "N paragraphs differ": paragraphs the page changed, added or dropped.
    var paragraphsDiffer: Int
    /// The paragraphs that differ, in the note's order, as "− old / + new" rows; at most 100 (the core's limit),
    /// so `paragraphsDiffer` can be larger.
    var changes: [WebNoteText.Change] = []
}

// MARK: - Backends

enum PDFPasswordError: Error {
    case required, incorrect, cancelled
}

/// The library side of documents. The core library and the stub conform to it
/// in their own files, so `LibraryBackend` stays as it was.
protocol DocumentLibrary: AnyObject {
    func openPdfWithPassword(path: String, password: String?) throws -> DocumentBackend
    func openDocument(_ path: String) throws -> DocumentBackend
    /// DOC-12 through the core: turns the page's HTML into `<title>.pdf` in `parent`.
    func importWebPage(url: String, html: String, into parent: String) throws -> LibraryEntry
    /// DOC-16 "Save as note": the core fetches the page once as an anonymous
    /// visitor and writes its readable part as a Markdown note in `parent`.
    /// Blocking. Fails with `no-readable-part` (offer "Save as PDF") or
    /// `network:` (keep the link with `queueWebPage`).
    func saveWebNote(url: String, into parent: String) throws -> WebNoteResult
    /// "Update the note": fetches the page again and merges only the
    /// paragraphs it changed into the note's text, keeping highlights and the
    /// person's own writing. Blocking. The note is not changed here.
    func mergeWebNote(_ path: String) throws -> WebNoteMerge
    /// No network: keeps the link to save later (device data).
    func queueWebPage(url: String, into parent: String) throws
    /// Back online: saves the waiting links.
    func savePendingWebPages() throws -> [WebNoteResult]
    /// A library tile: an EPUB's cover image (PNG or JPEG), nil when there is none.
    func epubCover(_ path: String) -> Data?
    /// Records where a PDF the app made itself came from, in `File.pdf.md`
    /// (`source-url`, `saved`, `author`, `published`, `source-original`,
    /// `conversion-method`; item 12).
    func setDocumentMeta(_ path: String, _ meta: [DocumentMeta.Field]) throws
}

/// What the app records about a PDF it made itself (item 12).
enum DocumentMeta {
    struct Field: Equatable {
        let key: String
        let value: String
    }

    /// "2026-10-27T10:00:00Z": UTC, whole seconds.
    static func timestamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.string(from: date)
    }

    /// A full-page web save: its address, when, and author and date when the page names them.
    static func webSave(url: URL, saved: Date, page: WebPageMeta = WebPageMeta()) -> [Field] {
        var fields = [Field(key: "source-url", value: url.absoluteString), Field(key: "saved", value: timestamp(saved))]
        if let author = page.author { fields.append(Field(key: "author", value: author)) }
        if let published = page.published { fields.append(Field(key: "published", value: published)) }
        return fields
    }

    /// An Office file the system laid out and printed.
    static func officeConversion(original: String) -> [Field] {
        [Field(key: "source-original", value: original), Field(key: "conversion-method", value: "webkit-print")]
    }
}

/// Author and publication date a web page states in its `<meta>` tags.
struct WebPageMeta: Equatable {
    var author: String?
    var published: String?

    init(author: String? = nil, published: String? = nil) {
        self.author = author
        self.published = published
    }

    init(html: String) {
        author = Self.content(of: ["author", "article:author", "dc.creator", "parsely-author"], in: html)
        published = Self.content(of: ["article:published_time", "datePublished", "dc.date", "date", "pubdate"], in: html)
    }

    /// The `content` of the first `<meta name=… | property=… | itemprop=…>` with one of `names`.
    static func content(of names: [String], in html: String) -> String? {
        let tags = html.matches(of: /<meta\b[^>]*>/.ignoresCase())
        for name in names {
            for tag in tags {
                let text = String(tag.output)
                guard let key = attribute(["name", "property", "itemprop"], in: text), key.lowercased() == name.lowercased(),
                      let value = attribute(["content"], in: text)?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !value.isEmpty, !value.hasPrefix("http") else { continue }
                return value
            }
        }
        return nil
    }

    private static func attribute(_ names: [String], in tag: String) -> String? {
        for name in names {
            let pattern = try! Regex("\\b\(name)\\s*=\\s*(\"([^\"]*)\"|'([^']*)')").ignoresCase()
            if let match = tag.firstMatch(of: pattern) {
                let value = match.output[2].substring ?? match.output[3].substring
                if let value { return String(value) }
            }
        }
        return nil
    }
}

/// An open PDF or EPUB. Every method may be called from a background thread.
protocol DocumentBackend: AnyObject {
    /// The document's path in the library.
    var path: String { get }
    func kind() -> DocumentKind
    func title() -> String
    func pageCount() -> Int
    func pageSize(_ page: Int) -> CGSize
    func outline() throws -> [DocOutlineItem]
    /// Empty when the PDF doesn't allow copying text (Q-DOC-6).
    func pageText(_ page: Int) throws -> [DocTextLine]
    func search(_ query: String, limit: Int) throws -> [DocSearchHit]
    /// PNG.
    func renderPage(_ page: Int, scale: CGFloat) throws -> Data
    /// PNG of `rect` (page points) at `scale` pixels per point.
    func renderTile(_ page: Int, scale: CGFloat, rect: CGRect) throws -> Data
    /// The ink layer of a PDF page in `File.pdf.ink/`, the same API as a notebook page.
    func openInkPage(_ page: Int) throws -> PageBackend
    /// Extra margin on the right of the page, in points (DOC-05).
    func margin(_ page: Int) -> CGFloat
    func setMargin(_ page: Int, width: CGFloat) throws
    func highlights() throws -> [DocHighlight]
    func addHighlight(page: Int?, rects: [CGRect], cfi: String?, quote: String, color: String, note: String) throws -> DocHighlight
    /// Like `addHighlight` with a kind (Underline and Strikethrough, Mark A1).
    func addAnnotation(kind: DocMarkKind, page: Int?, rects: [CGRect], cfi: String?, quote: String, color: String,
                       note: String) throws -> DocHighlight
    func updateHighlight(id: String, color: String, note: String) throws
    /// Switches a mark between highlight, underline and strikethrough
    /// (flow 4, Mark A2); a note keeps its kind.
    func setHighlightKind(id: String, kind: DocMarkKind) throws
    func deleteHighlight(id: String) throws
    /// "Your outline": the reader's own headings, in page order.
    func ownOutline() -> [DocOwnOutlineEntry]
    /// Adds a heading (`id` nil) or renames and moves one; returns its id.
    @discardableResult
    func setOwnOutlineEntry(id: String?, title: String, level: Int, page: Int?, href: String?) throws -> String
    func removeOwnOutlineEntry(id: String) throws
    /// "Insert page after": a page of your own after PDF page `page`, with a
    /// built-in paper (`blank`, `lined`, `dotted`, `grid`). Returns its ink page id.
    func insertPageAfter(_ page: Int, paper: String) throws -> String
    /// PDF pages and inserted pages in reading order.
    func readingOrder() -> [DocReadingPage]
    /// Removes an inserted page; PDF pages cannot be removed.
    func deleteInsertedPage(_ inkPage: String) throws
    /// The ink of an inserted page, like `openInkPage` for a PDF page.
    func openInsertedPage(_ inkPage: String) throws -> PageBackend
    func bookmarks() -> [DocumentBookmark]
    /// Returns the new bookmark's id.
    @discardableResult func addBookmark(page: Int?, href: String?, title: String) throws -> String
    func removeBookmark(id: String) throws
    func formFields(_ page: Int) throws -> [DocFormField]
    func setFormValue(fieldID: String, value: String) throws
    /// Ink, highlights and form values into a new file at an absolute path.
    func exportPDF(to destination: String, flatten: Bool) throws
    /// Appends the image and a `#page=N` link to the note; returns the note's path.
    func excerpt(page: Int, rect: CGRect, png: Data, notePath: String) throws -> String
    func epubPosition() -> EpubPosition?
    func setEpubPosition(_ position: EpubPosition) throws
    func epubTOC() throws -> [DocOutlineItem]
    func epubResource(_ href: String) throws -> Data
    /// The PDF page to open at (from 0): the newest of all devices; nil before the first.
    func readingPage() -> Int?
    func setReadingPage(_ page: Int) throws
    /// Writes the `.md` and the ink; on pause and close.
    func save() throws
    /// Like `save`, and always writes the reading position into the `.md`; on close.
    func close() throws
}

extension LibraryBackend {
    /// The document side of the library, when this backend has one.
    var documents: DocumentLibrary? { self as? DocumentLibrary }
}

// MARK: - Helpers

enum DocSnippet {
    /// Splits a snippet with U+0002 ... U+0003 marks into plain and matched parts.
    static func parts(_ snippet: String) -> [(text: String, isMatch: Bool)] {
        var result: [(String, Bool)] = []
        var current = ""
        var inMatch = false
        for ch in snippet {
            if ch == "\u{2}" || ch == "\u{3}" {
                if !current.isEmpty { result.append((current, inMatch)) }
                current = ""
                inMatch = ch == "\u{2}"
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty { result.append((current, inMatch)) }
        return result.map { (text: $0.0, isMatch: $0.1) }
    }

    /// The snippet without its marks.
    static func plain(_ snippet: String) -> String {
        snippet.replacingOccurrences(of: "\u{2}", with: "").replacingOccurrences(of: "\u{3}", with: "")
    }
}

extension DocumentBackend {
    /// The highlight as the document has it now, with what other devices
    /// changed since the reader loaded it; nil when it is gone.
    func currentHighlight(id: String) -> DocHighlight? {
        (try? highlights())?.first { $0.id == id }
    }

    /// Changes only the colour or only the note. The core replaces both, so
    /// the other one is read fresh from the document right before: an
    /// in-memory copy would put back a note (or colour) another device
    /// changed meanwhile.
    func updateHighlight(id: String, color: String?, note: String?, fallback: DocHighlight) throws {
        let current = currentHighlight(id: id) ?? fallback
        try updateHighlight(id: id, color: color ?? current.color, note: note ?? current.note)
    }
}
