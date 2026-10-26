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

    /// The area to hit test and scroll to.
    var bounds: CGRect { InkGeometry.union(rects) }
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

// MARK: - Backends

/// The library side of documents. The core library and the stub conform to it
/// in their own files, so `LibraryBackend` stays as it was.
protocol DocumentLibrary: AnyObject {
    func openDocument(_ path: String) throws -> DocumentBackend
    /// DOC-12 through the core: turns the page's HTML into `<title>.pdf` in `parent`.
    func importWebPage(url: String, html: String, into parent: String) throws -> LibraryEntry
    /// A library tile: an EPUB's cover image (PNG or JPEG), nil when there is none.
    func epubCover(_ path: String) -> Data?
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
    func updateHighlight(id: String, color: String, note: String) throws
    func deleteHighlight(id: String) throws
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
