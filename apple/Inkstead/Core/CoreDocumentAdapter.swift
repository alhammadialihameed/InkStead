// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the M3 document API of the UniFFI module `InksteadCore` (InkDocument
// and its records) to DocumentTypes.swift. Compiled only when the core is
// linked; the stub is in StubDocument.swift. Like CoreAdapter.swift, calls are
// written with `try` throughout so the file builds whichever way the core
// declares its errors.

#if canImport(InksteadCore)
import CoreGraphics
import Foundation
import InksteadCore

// MARK: - Conversions

/// UniFFI maps `Vec<u8>` to `Data` or to `[UInt8]` depending on its version;
/// these overloads take either and give either, chosen by the call site.
private func bytes(_ value: Data) -> Data { value }
private func bytes(_ value: [UInt8]) -> Data { Data(value) }
private func coreBytes(_ value: Data) -> Data { value }
private func coreBytes(_ value: Data) -> [UInt8] { [UInt8](value) }

private func u32(_ value: Int) -> UInt32 {
    UInt32(clamping: max(0, value))
}

extension CGRect {
    init(_ rect: DocRect) {
        self.init(x: CGFloat(rect.x), y: CGFloat(rect.y), width: CGFloat(rect.width), height: CGFloat(rect.height))
    }

    var docRect: DocRect {
        DocRect(x: Float(minX), y: Float(minY), width: Float(width), height: Float(height))
    }
}

extension DocHighlight {
    init(_ h: Highlight) {
        self.init(
            id: h.id, page: h.page.map { Int($0) }, rects: h.rects.map(CGRect.init), cfi: h.cfi,
            quote: h.quote, color: h.color, note: h.note, createdMs: h.createdMs,
            kind: DocMarkKind(rawValue: h.kind) ?? .highlight
        )
    }
}

extension DocFormField {
    init(_ f: FormField) {
        let kind: DocFieldKind
        switch f.kind {
        case .text: kind = .text
        case .checkbox: kind = .checkbox
        case .radio: kind = .radio
        }
        self.init(
            id: f.id, name: f.name, kind: kind, page: Int(f.page), rect: CGRect(f.rect), value: f.value,
            options: f.options, readOnly: f.readOnly
        )
    }
}

private func outlineItems(_ entries: [OutlineEntry]) -> [DocOutlineItem] {
    entries.enumerated().map { index, entry in
        DocOutlineItem(
            index: index, title: entry.title, level: Int(entry.level), page: entry.page.map { Int($0) }, href: entry.href
        )
    }
}

// MARK: - Library

extension CoreLibraryBackend: DocumentLibrary {
    func openDocument(_ path: String) throws -> DocumentBackend {
        do {
            return try CoreDocumentBackend(library.openDocument(path: path), path: path)
        } catch InksteadError.PdfPasswordRequired {
            throw PDFPasswordError.required
        }
    }

    func openPdfWithPassword(path: String, password: String?) throws -> DocumentBackend {
        do {
            return try CoreDocumentBackend(library.openPdfWithPassword(path: path, password: password), path: path)
        } catch InksteadError.PdfPasswordIncorrect {
            throw PDFPasswordError.incorrect
        } catch InksteadError.PdfOpenCancelled {
            throw PDFPasswordError.cancelled
        }
    }

    func importWebPage(url: String, html: String, into parent: String) throws -> LibraryEntry {
        try LibraryEntry(library.importWebPage(url: url, html: html, parent: parent))
    }

    func epubCover(_ path: String) -> Data? {
        try? library.documentThumbnail(path: path, maxPx: 480)
    }

    func saveWebNote(url: String, into parent: String) throws -> WebNoteResult {
        WebNoteResult(try library.saveWebNote(url: url, parent: parent))
    }

    func mergeWebNote(_ path: String) throws -> WebNoteMerge {
        let merged = try library.mergeWebNote(path: path)
        return WebNoteMerge(text: merged.text, paragraphsDiffer: Int(merged.paragraphsDiffer),
                            changes: merged.changes.map { WebNoteText.Change(removed: $0.old ?? "", added: $0.new ?? "") })
    }

    func queueWebPage(url: String, into parent: String) throws {
        try library.queueWebPage(url: url, parent: parent)
    }

    func savePendingWebPages() throws -> [WebNoteResult] {
        try library.savePendingWebPages().map(WebNoteResult.init)
    }

    func setDocumentMeta(_ path: String, _ meta: [DocumentMeta.Field]) throws {
        try library.setDocumentMeta(path: path, keys: meta.map(\.key), values: meta.map(\.value))
    }
}

// MARK: - Document

final class CoreDocumentBackend: DocumentBackend {
    let document: InkDocument
    let path: String

    init(_ document: InkDocument, path: String) {
        self.document = document
        self.path = path
    }

    func kind() -> DocumentKind {
        switch (try? document.kind()) ?? .pdf {
        case .pdf: .pdf
        case .epub: .epub
        }
    }

    func title() -> String {
        (try? document.title()) ?? LibraryPath.stem(path)
    }

    func pageCount() -> Int {
        Int((try? document.pageCount()) ?? 0)
    }

    func pageSize(_ page: Int) -> CGSize {
        guard let size = try? document.pageSize(page: u32(page)) else { return Units.a4 }
        return CGSize(width: CGFloat(size.width), height: CGFloat(size.height))
    }

    func outline() throws -> [DocOutlineItem] {
        try outlineItems(document.outline())
    }

    func pageText(_ page: Int) throws -> [DocTextLine] {
        try document.pageText(page: u32(page)).map { DocTextLine(text: $0.text, rects: $0.rects.map(CGRect.init)) }
    }

    func search(_ query: String, limit: Int) throws -> [DocSearchHit] {
        try document.search(query: query, limit: u32(limit)).enumerated().map { index, hit in
            DocSearchHit(
                page: hit.page.map { Int($0) }, href: hit.href, rects: hit.rects.map(CGRect.init),
                snippet: hit.snippet, index: index
            )
        }
    }

    func renderPage(_ page: Int, scale: CGFloat) throws -> Data {
        try bytes(document.renderPage(page: u32(page), scale: Float(scale)))
    }

    func renderTile(_ page: Int, scale: CGFloat, rect: CGRect) throws -> Data {
        try bytes(document.renderTile(page: u32(page), scale: Float(scale), rect: rect.docRect))
    }

    func openInkPage(_ page: Int) throws -> PageBackend {
        try CorePageBackend(document.openInkPage(page: u32(page)))
    }

    func margin(_ page: Int) -> CGFloat {
        CGFloat((try? document.margin(page: u32(page))) ?? 0)
    }

    func setMargin(_ page: Int, width: CGFloat) throws {
        try document.setMargin(page: u32(page), widthPt: Float(width))
    }

    func highlights() throws -> [DocHighlight] {
        try document.highlights().map(DocHighlight.init)
    }

    func addHighlight(page: Int?, rects: [CGRect], cfi: String?, quote: String, color: String, note: String) throws -> DocHighlight {
        try DocHighlight(document.addHighlight(
            page: page.map { u32($0) }, rects: rects.map(\.docRect), cfi: cfi, quote: quote, color: color, note: note
        ))
    }

    func addAnnotation(kind: DocMarkKind, page: Int?, rects: [CGRect], cfi: String?, quote: String, color: String,
                       note: String) throws -> DocHighlight {
        try DocHighlight(document.addAnnotation(
            kind: kind.rawValue, page: page.map { u32($0) }, rects: rects.map(\.docRect), cfi: cfi, quote: quote,
            color: color, note: note
        ))
    }

    func updateHighlight(id: String, color: String, note: String) throws {
        try document.updateHighlight(id: id, color: color, note: note)
    }

    func setHighlightKind(id: String, kind: DocMarkKind) throws {
        try document.setHighlightKind(id: id, kind: kind.rawValue)
    }

    func ownOutline() -> [DocOwnOutlineEntry] {
        document.ownOutline().map {
            DocOwnOutlineEntry(id: $0.id, title: $0.title, level: Int($0.level), page: $0.page.map { Int($0) }, href: $0.href,
                               createdMs: $0.createdMs)
        }
    }

    func setOwnOutlineEntry(id: String?, title: String, level: Int, page: Int?, href: String?) throws -> String {
        try document.setOwnOutlineEntry(id: id, title: title, level: UInt8(clamping: min(max(level, 1), 6)),
                                        page: page.map { u32($0) }, href: href)
    }

    func removeOwnOutlineEntry(id: String) throws {
        try document.removeOwnOutlineEntry(id: id)
    }

    func insertPageAfter(_ page: Int, paper: String) throws -> String {
        try document.insertPageAfter(page: u32(page), paper: paper)
    }

    func readingOrder() -> [DocReadingPage] {
        document.readingOrder().map { DocReadingPage(pdfPage: $0.pdfPage.map { Int($0) }, inkPage: $0.inkPage) }
    }

    func deleteInsertedPage(_ inkPage: String) throws {
        try document.deleteInsertedPage(inkPage: inkPage)
    }

    func openInsertedPage(_ inkPage: String) throws -> PageBackend {
        try CorePageBackend(document.openInsertedPage(inkPage: inkPage))
    }

    func deleteHighlight(id: String) throws {
        try document.deleteHighlight(id: id)
    }

    func bookmarks() -> [DocumentBookmark] {
        document.bookmarks().map {
            DocumentBookmark(id: $0.id, page: $0.page.map(Int.init), href: $0.href, title: $0.title, createdMs: $0.createdMs)
        }
    }

    func addBookmark(page: Int?, href: String?, title: String) throws -> String {
        try document.addBookmark(page: page.map { u32($0) }, href: href, title: title)
    }

    func removeBookmark(id: String) throws {
        try document.removeBookmark(id: id)
    }

    func formFields(_ page: Int) throws -> [DocFormField] {
        try document.formFields(page: u32(page)).map(DocFormField.init)
    }

    func setFormValue(fieldID: String, value: String) throws {
        try document.setFormValue(fieldId: fieldID, value: value)
    }

    func exportPDF(to destination: String, flatten: Bool) throws {
        try document.exportPdf(destPath: destination, flatten: flatten)
    }

    func excerpt(page: Int, rect: CGRect, png: Data, notePath: String) throws -> String {
        try document.excerpt(page: u32(page), rect: rect.docRect, png: coreBytes(png), notePath: notePath)
    }

    func epubPosition() -> EpubPosition? {
        guard let location = (try? document.epubPosition()) ?? nil else { return nil }
        return EpubPosition(href: location.href, cfi: location.cfi, progression: Double(location.progression))
    }

    func setEpubPosition(_ position: EpubPosition) throws {
        try document.setEpubPosition(loc: EpubLocation(
            href: position.href, cfi: position.cfi, progression: Float(min(max(position.progression, 0), 1))
        ))
    }

    func epubTOC() throws -> [DocOutlineItem] {
        try outlineItems(document.epubToc())
    }

    func epubResource(_ href: String) throws -> Data {
        try bytes(document.epubResource(href: href))
    }

    func readingPage() -> Int? {
        document.readingPage().map { Int($0) }
    }

    func setReadingPage(_ page: Int) throws {
        try document.setReadingPage(page: u32(page))
    }

    func save() throws {
        try document.save()
    }

    func close() throws {
        try document.closeDocument()
    }
}

extension WebNoteResult {
    init(_ n: WebNote) {
        self.init(
            path: n.path, title: n.title, partial: n.partial, pictures: n.pictures, missingPictures: n.missingPictures)
    }
}
#endif
