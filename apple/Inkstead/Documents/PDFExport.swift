// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import CoreText
import Foundation
import PDFKit
import SwiftUI
import UIKit

/// How annotations are written into an exported PDF (`4:pdf-export`).
enum PDFExportKind: String, CaseIterable, Identifiable, Hashable {
    case flattened
    case layers
    case original

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .flattened: "Flattened"
        case .layers: "With annotation layers"
        case .original: "Original only"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .flattened: "Ink, highlights and form values become part of the page. They look the same everywhere."
        case .layers: "Ink and highlights stay editable in other PDF apps, and form fields stay fillable."
        case .original: "The PDF as it came in, without your notes."
        }
    }
}

/// Which pages to include in an exported PDF (`4:pdf-export`).
enum PDFExportPageScope: String, CaseIterable, Identifiable, Hashable {
    case all
    case chapter
    case withNotes
    case range

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: L10n.tr("All")
        case .chapter: L10n.tr("The chapter")
        case .withNotes: L10n.tr("With notes")
        case .range: L10n.tr("Range…")
        }
    }
}

/// How added extra margins are handled in an exported PDF (`4:pdf-export`).
enum PDFExportMarginMode: String, CaseIterable, Identifiable, Hashable {
    case keep
    case fitToPage
    case leaveOut

    var id: String { rawValue }

    var title: String {
        switch self {
        case .keep: L10n.tr("Keep")
        case .fitToPage: L10n.tr("Fit to page")
        case .leaveOut: L10n.tr("Leave out")
        }
    }

    var detail: String {
        switch self {
        case .keep: L10n.tr("Keep the wider page with the extra margin beside it.")
        case .fitToPage: L10n.tr("Scale the page and margin together to fit the original page size.")
        case .leaveOut: L10n.tr("Export only the original PDF page without the added margin.")
        }
    }
}

/// Full option set for the Flow 4 PDF export sheet.
struct PDFExportOptions: Equatable, Hashable {
    var kind: PDFExportKind = .flattened
    var pageScope: PDFExportPageScope = .all
    var pageRangeText: String = ""
    var includeHighlightsAndNotes: Bool = true
    var includeInk: Bool = true
    var includeInsertedPages: Bool = true
    var includeNotesAppendix: Bool = false
    var addSearchableText: Bool = true
    var extraMargins: PDFExportMarginMode = .keep
    var protectWithPassword: Bool = false
    var password: String = ""
    var confirmPassword: String = ""
    var fileName: String = ""
    var saveNextToOriginal: Bool = true

    var passwordValidationError: EncryptedArchiveHelper.ValidationError? {
        guard protectWithPassword else { return nil }
        return EncryptedArchiveHelper.validate(password: password, confirmation: confirmPassword)
    }
}

/// Sanitizes and builds export file names, always ending in `.pdf`.
enum PDFExportFileName {
    static func defaultStem(for path: String, kind: PDFExportKind) -> String {
        let stem = LibraryPath.stem(path)
        let base = stem.isEmpty ? L10n.tr("Document") : stem
        switch kind {
        case .original:
            return base
        case .flattened, .layers:
            return L10n.tr("\(base) (annotated)")
        }
    }

    static func defaultFileName(for path: String, kind: PDFExportKind) -> String {
        defaultStem(for: path, kind: kind) + ".pdf"
    }

    static func sanitized(_ raw: String, fallbackPath: String, kind: PDFExportKind) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var cleaned = trimmed
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\0", with: "")
        while cleaned.hasPrefix(".") {
            cleaned.removeFirst()
        }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty || cleaned.lowercased() == ".pdf" {
            return defaultFileName(for: fallbackPath, kind: kind)
        }
        if cleaned.lowercased().hasSuffix(".pdf") {
            let stem = String(cleaned.dropLast(4)).trimmingCharacters(in: .whitespacesAndNewlines)
            return stem.isEmpty ? defaultFileName(for: fallbackPath, kind: kind) : stem + ".pdf"
        }
        return cleaned + ".pdf"
    }
}

/// Resolves which 0-based PDF page indices to export for a given scope.
enum PDFExportPageSelector {
    static func resolve(
        scope: PDFExportPageScope,
        rangeText: String,
        pageCount: Int,
        currentChapterRange: Range<Int>?,
        pagesWithNotes: Set<Int>
    ) -> Result<[Int], NotebookPageRangeParser.RangeError> {
        guard pageCount > 0 else { return .success([]) }
        switch scope {
        case .all:
            return .success(Array(0..<pageCount))
        case .chapter:
            if let range = currentChapterRange {
                let lower = max(0, min(range.lowerBound, pageCount - 1))
                let upper = max(lower + 1, min(range.upperBound, pageCount))
                return .success(Array(lower..<upper))
            }
            return .success(Array(0..<pageCount))
        case .withNotes:
            return .success(pagesWithNotes.filter { $0 >= 0 && $0 < pageCount }.sorted())
        case .range:
            return NotebookPageRangeParser.parse(rangeText, pageCount: pageCount)
        }
    }
}

/// Dynamic size estimator for the Flow 4 PDF export sheet button.
enum PDFExportSizeEstimator {
    static func estimateBytes(
        sourceFileBytes: Int64,
        totalPageCount: Int,
        selectedPageCount: Int,
        insertedPageCount: Int,
        highlightCount: Int,
        strokeCount: Int,
        ocrWordCount: Int,
        marginPageCount: Int,
        options: PDFExportOptions
    ) -> Int64 {
        let total = Int64(max(1, totalPageCount))
        let selected = Int64(max(1, selectedPageCount))
        let basePerPage = sourceFileBytes > 0 ? max(16_000, sourceFileBytes / total) : 48_000
        var bytes = 8_192 + basePerPage * selected

        if options.kind != .original {
            if options.includeHighlightsAndNotes {
                bytes += Int64(max(0, highlightCount)) * 420
            }
            if options.includeInk {
                bytes += Int64(max(0, strokeCount)) * 520
            }
            if options.includeInsertedPages && insertedPageCount > 0 {
                bytes += Int64(insertedPageCount) * 24_000
            }
            if options.includeNotesAppendix && highlightCount > 0 {
                let appendixPages = Int64(max(1, (highlightCount + 5) / 6))
                bytes += appendixPages * 18_000
            }
            if options.extraMargins != .leaveOut && marginPageCount > 0 {
                let factor: Int64 = options.extraMargins == .keep ? 6_000 : 4_000
                bytes += Int64(min(marginPageCount, selectedPageCount)) * factor
            }
        }
        if options.addSearchableText && ocrWordCount > 0 {
            bytes += Int64(ocrWordCount) * 48
        }
        if options.protectWithPassword {
            bytes += 4_096
        }
        return max(4_096, bytes)
    }

    static func formattedSize(bytes: Int64) -> String {
        NotebookExportSizeEstimator.formattedSize(bytes: bytes)
    }
}

/// Snapshot of an inserted ink page to include in a PDF export.
struct PDFExportInsertedPage {
    var id: String
    var paper: String
    var size: CGSize
    var strokes: [InkStroke]
}

/// Self-contained data snapshot for building an exported PDF off the main thread.
struct PDFExportInput {
    var sourcePDF: PDFDocument
    var sourceFileURL: URL?
    var documentTitle: String
    var highlightsByPage: [Int: [DocHighlight]]
    var strokesByPage: [Int: [InkStroke]]
    var marginsByPage: [Int: CGFloat]
    var insertedPagesAfter: [Int: [PDFExportInsertedPage]]
    var ocrWordsByPage: [Int: [ScanWord]]
    var pageLabels: [Int: String]
}

enum PDFExportError: LocalizedError {
    case noPagesSelected
    case invalidPassword(EncryptedArchiveHelper.ValidationError)
    case writeFailed

    var errorDescription: String? {
        switch self {
        case .noPagesSelected:
            return L10n.tr("No pages match the selected export range.")
        case .invalidPassword(let error):
            return error.message
        case .writeFailed:
            return L10n.tr("Couldn't write the exported PDF.")
        }
    }
}

/// Builds a PDF according to Flow 4 export options: page selection, annotations,
/// ink, inserted pages, extra margin handling, invisible OCR text, notes appendix,
/// and optional PDFKit password encryption.
enum PDFExporter {
    static func export(
        input: PDFExportInput,
        options: PDFExportOptions,
        selectedPages: [Int],
        to destinationURL: URL
    ) throws {
        guard !selectedPages.isEmpty else { throw PDFExportError.noPagesSelected }
        if let passwordError = options.passwordValidationError {
            throw PDFExportError.invalidPassword(passwordError)
        }

        let allPagesSelected = selectedPages.count == input.sourcePDF.pageCount
            && selectedPages == Array(0..<input.sourcePDF.pageCount)
        let hasOCRToEmbed = options.addSearchableText && selectedPages.contains { !(input.ocrWordsByPage[$0] ?? []).isEmpty }

        // Fast path: untouched original file with all pages, no password, no OCR layer.
        if options.kind == .original,
           allPagesSelected,
           !options.protectWithPassword,
           !hasOCRToEmbed,
           let sourceFileURL = input.sourceFileURL {
            if FileManager.default.fileExists(atPath: destinationURL.path(percentEncoded: false)) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.copyItem(at: sourceFileURL, to: destinationURL)
            return
        }

        let output = PDFDocument()
        var outputIndex = 0

        for pageIndex in selectedPages {
            guard let sourcePage = input.sourcePDF.page(at: pageIndex) else { continue }
            let renderedPage = makeExportedPage(
                sourcePage: sourcePage,
                pageIndex: pageIndex,
                input: input,
                options: options
            )
            if let renderedPage {
                output.insert(renderedPage, at: outputIndex)
                outputIndex += 1
            }

            if options.kind != .original && options.includeInsertedPages,
               let insertedList = input.insertedPagesAfter[pageIndex], !insertedList.isEmpty {
                for inserted in insertedList {
                    if let page = makeInsertedPage(inserted, includeInk: options.includeInk) {
                        output.insert(page, at: outputIndex)
                        outputIndex += 1
                    }
                }
            }
        }

        if options.kind != .original && options.includeNotesAppendix {
            let appendixPages = makeAppendixPages(input: input, selectedPages: selectedPages)
            for page in appendixPages {
                output.insert(page, at: outputIndex)
                outputIndex += 1
            }
        }

        guard output.pageCount > 0 else { throw PDFExportError.noPagesSelected }

        var writeOptions: [PDFDocumentWriteOption: Any] = [:]
        if options.protectWithPassword && !options.password.isEmpty {
            writeOptions[.userPasswordOption] = options.password
            writeOptions[.ownerPasswordOption] = options.password
        }

        guard output.write(to: destinationURL, withOptions: writeOptions) else {
            throw PDFExportError.writeFailed
        }
    }

    // MARK: - Page rendering

    private static func makeExportedPage(
        sourcePage: PDFPage,
        pageIndex: Int,
        input: PDFExportInput,
        options: PDFExportOptions
    ) -> PDFPage? {
        let crop = sourcePage.bounds(for: .cropBox)
        let space = PageSpace(crop: crop, rotation: sourcePage.rotation)
        let visibleSize = space.visibleSize
        guard visibleSize.width > 0, visibleSize.height > 0 else { return nil }

        let rawMargin = (options.kind == .original || options.extraMargins == .leaveOut)
            ? 0
            : max(0, input.marginsByPage[pageIndex] ?? 0)
        let ocrWords = options.addSearchableText ? (input.ocrWordsByPage[pageIndex] ?? []) : []
        let highlights = (options.kind != .original && options.includeHighlightsAndNotes)
            ? (input.highlightsByPage[pageIndex] ?? [])
            : []
        let strokes = (options.kind != .original && options.includeInk)
            ? (input.strokesByPage[pageIndex] ?? [])
            : []

        // Original mode without OCR or margin changes can copy the PDFPage directly.
        if options.kind == .original && ocrWords.isEmpty {
            return (sourcePage.copy() as? PDFPage) ?? sourcePage
        }

        // Annotation-layers mode without margin expansion or OCR can clone the page and attach PDFAnnotations.
        if options.kind == .layers && rawMargin == 0 && ocrWords.isEmpty {
            let page = (sourcePage.copy() as? PDFPage) ?? sourcePage
            attachPDFAnnotations(to: page, space: space, highlights: highlights, strokes: strokes)
            return page
        }

        let (outputSize, contentScale, contentOffsetY) = pageLayout(
            visibleSize: visibleSize,
            marginWidth: rawMargin,
            mode: options.extraMargins
        )

        let bounds = CGRect(origin: .zero, size: outputSize)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)
        let data = renderer.pdfData { ctx in
            ctx.beginPage()
            let cg = ctx.cgContext

            // White page background.
            cg.setFillColor(UIColor.white.cgColor) // ink-content: PDF page paper background
            cg.fill(bounds)

            // Draw the base PDF page and optional margin inside the scaled content coordinate frame.
            cg.saveGState()
            cg.translateBy(x: 0, y: contentOffsetY)
            cg.scaleBy(x: contentScale, y: contentScale)

            // Clip to original page when leaving out extra margins.
            if options.extraMargins == .leaveOut {
                cg.clip(to: CGRect(origin: .zero, size: visibleSize))
            }

            // Draw original PDF page mapped into visible top-left (y-down) coordinates.
            drawSourcePDFPage(sourcePage, space: space, in: cg)

            // Draw extra margin ruled paper to the right of the original page.
            if rawMargin > 0 {
                drawMarginArea(
                    rect: CGRect(x: visibleSize.width, y: 0, width: rawMargin, height: visibleSize.height),
                    in: cg
                )
            }

            // Draw flattened highlights and ink when in flattened mode.
            if options.kind == .flattened {
                drawHighlights(highlights, in: cg)
                drawStrokes(strokes, in: cg)
            }

            // Embed invisible searchable OCR text (PDF rendering mode 3 Tr).
            if !ocrWords.isEmpty {
                drawInvisibleOCRText(ocrWords, in: cg)
            }

            cg.restoreGState()
        }

        guard let doc = PDFDocument(data: data), let page = doc.page(at: 0) else { return nil }

        // In annotation-layers mode with margin/OCR re-render, attach live PDFAnnotations in output coordinates.
        if options.kind == .layers {
            let outputSpace = PageSpace(crop: CGRect(origin: .zero, size: outputSize), rotation: 0)
            let transformedHighlights = highlights.map { highlight -> DocHighlight in
                var copy = highlight
                copy.rects = highlight.rects.map { rect in
                    CGRect(
                        x: rect.origin.x * contentScale,
                        y: rect.origin.y * contentScale + contentOffsetY,
                        width: rect.width * contentScale,
                        height: rect.height * contentScale
                    )
                }
                return copy
            }
            let transformedStrokes = strokes.map { stroke -> InkStroke in
                var copy = stroke
                var scaled: [Float] = []
                scaled.reserveCapacity(stroke.outline.count)
                var i = 0
                while i + 1 < stroke.outline.count {
                    scaled.append(Float(CGFloat(stroke.outline[i]) * contentScale))
                    scaled.append(Float(CGFloat(stroke.outline[i + 1]) * contentScale + contentOffsetY))
                    i += 2
                }
                copy.outline = scaled
                return copy
            }
            attachPDFAnnotations(to: page, space: outputSpace, highlights: transformedHighlights, strokes: transformedStrokes)
        }

        return page
    }

    /// Computes output page dimensions and scale/offset for Keep / Fit to page / Leave out.
    static func pageLayout(
        visibleSize: CGSize,
        marginWidth: CGFloat,
        mode: PDFExportMarginMode
    ) -> (outputSize: CGSize, scale: CGFloat, offsetY: CGFloat) {
        guard marginWidth > 0 else { return (visibleSize, 1.0, 0) }
        switch mode {
        case .keep:
            return (CGSize(width: visibleSize.width + marginWidth, height: visibleSize.height), 1.0, 0)
        case .fitToPage:
            let totalWidth = visibleSize.width + marginWidth
            let scale = visibleSize.width / max(totalWidth, 1)
            let scaledHeight = visibleSize.height * scale
            let offsetY = max(0, (visibleSize.height - scaledHeight) / 2)
            return (visibleSize, scale, offsetY)
        case .leaveOut:
            return (visibleSize, 1.0, 0)
        }
    }

    /// Draws `sourcePage` into a UIKit top-left y-down CGContext matching `space.visibleSize`.
    private static func drawSourcePDFPage(_ sourcePage: PDFPage, space: PageSpace, in cg: CGContext) {
        cg.saveGState()
        // Flip from UIKit y-down to PDF y-up across the visible page height.
        cg.translateBy(x: 0, y: space.visibleSize.height)
        cg.scaleBy(x: 1, y: -1)
        if let cgPage = sourcePage.pageRef {
            let transform = cgPage.getDrawingTransform(
                .cropBox,
                rect: CGRect(origin: .zero, size: space.visibleSize),
                rotate: 0,
                preserveAspectRatio: true
            )
            cg.concatenate(transform)
            cg.drawPDFPage(cgPage)
        } else {
            sourcePage.draw(with: .cropBox, to: cg)
        }
        cg.restoreGState()
    }

    private static func drawMarginArea(rect: CGRect, in cg: CGContext) {
        cg.saveGState()
        cg.setFillColor(UIColor(red: 0.985, green: 0.982, blue: 0.968, alpha: 1).cgColor) // ink-content: warm margin paper tint
        cg.fill(rect)
        // Divider line between PDF page and margin.
        cg.setStrokeColor(UIColor(white: 0.82, alpha: 1).cgColor) // ink-content: subtle margin divider rule
        cg.setLineWidth(0.75)
        cg.move(to: CGPoint(x: rect.minX, y: rect.minY))
        cg.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        cg.strokePath()
        // Faint horizontal writing lines every 24 pt.
        cg.setStrokeColor(UIColor(white: 0.88, alpha: 1).cgColor) // ink-content: ruled paper lines in margin
        cg.setLineWidth(0.5)
        var y = rect.minY + 36
        while y < rect.maxY - 12 {
            cg.move(to: CGPoint(x: rect.minX + 8, y: y))
            cg.addLine(to: CGPoint(x: rect.maxX - 8, y: y))
            y += 24
        }
        cg.strokePath()
        cg.restoreGState()
    }

    private static func drawHighlights(_ highlights: [DocHighlight], in cg: CGContext) {
        guard !highlights.isEmpty else { return }
        cg.saveGState()
        for highlight in highlights {
            switch highlight.kind {
            case .underline, .strikethrough:
                cg.setBlendMode(.normal)
                cg.setFillColor(DocMarkStyle.stroke(for: highlight.color, kind: highlight.kind))
                for rect in highlight.rects {
                    cg.fill(DocMarkStyle.line(for: rect, kind: highlight.kind))
                }
            case .highlight, .note:
                cg.setBlendMode(.multiply)
                cg.setFillColor(HighlightPalette.fill(for: highlight.color))
                for rect in highlight.rects {
                    cg.fill(rect)
                }
            }
        }
        cg.restoreGState()
    }

    private static func drawStrokes(_ strokes: [InkStroke], in cg: CGContext) {
        guard !strokes.isEmpty else { return }
        // Highlighter strokes under pen strokes (PEN-07).
        let highlighters = strokes.filter { $0.style.tool == .highlighter && $0.outline.count >= 6 }
        let pens = strokes.filter { $0.style.tool != .highlighter && $0.outline.count >= 6 }

        cg.saveGState()
        cg.setBlendMode(.multiply)
        for stroke in highlighters {
            let color = strokeCGColor(stroke.style, opacity: stroke.opacity)
            cg.setFillColor(color)
            cg.addPath(InkGeometry.path(outline: stroke.outline))
            cg.fillPath()
        }
        cg.setBlendMode(.normal)
        for stroke in pens {
            let color = strokeCGColor(stroke.style, opacity: stroke.opacity)
            cg.setFillColor(color)
            cg.addPath(InkGeometry.path(outline: stroke.outline))
            cg.fillPath()
        }
        cg.restoreGState()
    }

    private static func strokeCGColor(_ style: InkStyle, opacity: Float) -> CGColor {
        let base = InkColor(hex: style.color) ?? InkColor(red: 0.1, green: 0.1, blue: 0.1)
        let alpha: CGFloat = style.tool == .highlighter ? min(CGFloat(opacity), 0.45) : CGFloat(opacity)
        return CGColor(srgbRed: base.red, green: base.green, blue: base.blue, alpha: alpha)
    }

    /// Draws OCR words as invisible PDF text (`CGTextDrawingMode.invisible`, operator `3 Tr`)
    /// so exported scanned PDFs are searchable without changing visual appearance.
    private static func drawInvisibleOCRText(_ words: [ScanWord], in cg: CGContext) {
        for word in words {
            let text = word.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, word.rect.width > 0.5, word.rect.height > 0.5 else { continue }
            let fontSize = max(4, min(72, word.rect.height * 0.85))
            let font = CTFontCreateWithName("Helvetica" as CFString, fontSize, nil)
            let attrs: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
            ]
            let attrString = NSAttributedString(string: text, attributes: attrs)
            let line = CTLineCreateWithAttributedString(attrString)
            let lineWidth = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            let scaleX = lineWidth > 0 ? (word.rect.width / lineWidth) : 1.0

            cg.saveGState()
            cg.setTextDrawingMode(.invisible)
            // CoreText draws y-up; flip locally at the word's baseline in UIKit y-down coordinates.
            cg.translateBy(x: word.rect.minX, y: word.rect.maxY - word.rect.height * 0.15)
            cg.scaleBy(x: max(0.1, min(scaleX, 10.0)), y: -1)
            cg.textPosition = .zero
            CTLineDraw(line, cg)
            cg.restoreGState()
        }
    }

    /// Attaches native PDFKit annotations for highlights/notes and ink strokes (`With annotation layers`).
    private static func attachPDFAnnotations(
        to page: PDFPage,
        space: PageSpace,
        highlights: [DocHighlight],
        strokes: [InkStroke]
    ) {
        for highlight in highlights {
            let pageRects = highlight.rects.map { space.toPage($0) }.filter { !$0.isNull && !$0.isEmpty }
            guard let union = pageRects.reduce(nil as CGRect?, { acc, r in acc?.union(r) ?? r }) else { continue }
            let subtype: PDFAnnotationSubtype
            switch highlight.kind {
            case .highlight: subtype = .highlight
            case .underline: subtype = .underline
            case .strikethrough: subtype = .strikeOut
            case .note: subtype = .text
            }
            let annotation = PDFAnnotation(bounds: union, forType: subtype, withProperties: nil)
            if let inkColor = InkColor(hex: highlight.color) {
                annotation.color = UIColor(red: inkColor.red, green: inkColor.green, blue: inkColor.blue, alpha: 0.6) // ink-content: user highlight pigment in exported PDF
            }
            if !highlight.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                annotation.contents = highlight.note
            }
            if subtype == .highlight || subtype == .underline || subtype == .strikeOut {
                var quads: [NSValue] = []
                for rect in pageRects {
                    let local = rect.offsetBy(dx: -union.minX, dy: -union.minY)
                    quads.append(NSValue(cgPoint: CGPoint(x: local.minX, y: local.maxY)))
                    quads.append(NSValue(cgPoint: CGPoint(x: local.maxX, y: local.maxY)))
                    quads.append(NSValue(cgPoint: CGPoint(x: local.minX, y: local.minY)))
                    quads.append(NSValue(cgPoint: CGPoint(x: local.maxX, y: local.minY)))
                }
                annotation.quadrilateralPoints = quads
            }
            page.addAnnotation(annotation)
        }

        for stroke in strokes where stroke.outline.count >= 6 {
            var pagePoints: [CGPoint] = []
            pagePoints.reserveCapacity(stroke.outline.count / 2)
            var i = 0
            while i + 1 < stroke.outline.count {
                let visiblePoint = CGPoint(x: CGFloat(stroke.outline[i]), y: CGFloat(stroke.outline[i + 1]))
                pagePoints.append(space.toPage(visiblePoint))
                i += 2
            }
            guard !pagePoints.isEmpty else { continue }
            let xs = pagePoints.map(\.x)
            let ys = pagePoints.map(\.y)
            guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { continue }
            let pad = max(2, CGFloat(stroke.style.width))
            let bounds = CGRect(x: minX - pad, y: minY - pad, width: max(4, maxX - minX + pad * 2), height: max(4, maxY - minY + pad * 2))
            let annotation = PDFAnnotation(bounds: bounds, forType: .ink, withProperties: nil)
            let path = UIBezierPath()
            for (idx, pt) in pagePoints.enumerated() {
                let local = CGPoint(x: pt.x - bounds.minX, y: pt.y - bounds.minY)
                if idx == 0 { path.move(to: local) } else { path.addLine(to: local) }
            }
            path.close()
            annotation.add(path)
            let border = PDFBorder()
            border.lineWidth = max(1, CGFloat(stroke.style.width))
            annotation.border = border
            if let inkColor = InkColor(hex: stroke.style.color) {
                let alpha: CGFloat = stroke.style.tool == .highlighter ? 0.45 : CGFloat(stroke.opacity)
                annotation.color = UIColor(red: inkColor.red, green: inkColor.green, blue: inkColor.blue, alpha: alpha) // ink-content: user ink stroke pigment in exported PDF
            }
            page.addAnnotation(annotation)
        }
    }

    // MARK: - Inserted pages

    private static func makeInsertedPage(_ inserted: PDFExportInsertedPage, includeInk: Bool) -> PDFPage? {
        let size = CGSize(width: max(300, inserted.size.width), height: max(400, inserted.size.height))
        let bounds = CGRect(origin: .zero, size: size)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)
        let data = renderer.pdfData { ctx in
            ctx.beginPage()
            let cg = ctx.cgContext
            cg.setFillColor(UIColor.white.cgColor) // ink-content: inserted PDF page paper background
            cg.fill(bounds)
            drawPaperPattern(inserted.paper, in: bounds, context: cg)
            if includeInk {
                drawStrokes(inserted.strokes, in: cg)
            }
        }
        return PDFDocument(data: data)?.page(at: 0)
    }

    private static func drawPaperPattern(_ paper: String, in rect: CGRect, context cg: CGContext) {
        cg.saveGState()
        cg.setStrokeColor(UIColor(white: 0.86, alpha: 1).cgColor) // ink-content: paper template ruling
        cg.setFillColor(UIColor(white: 0.78, alpha: 1).cgColor) // ink-content: paper template dots
        cg.setLineWidth(0.5)
        let step: CGFloat = 24
        switch paper.lowercased() {
        case "lined":
            var y = step * 2
            while y < rect.maxY - step {
                cg.move(to: CGPoint(x: 24, y: y))
                cg.addLine(to: CGPoint(x: rect.maxX - 24, y: y))
                y += step
            }
            cg.strokePath()
        case "grid":
            var x: CGFloat = step
            while x < rect.maxX {
                cg.move(to: CGPoint(x: x, y: 0))
                cg.addLine(to: CGPoint(x: x, y: rect.maxY))
                x += step
            }
            var y: CGFloat = step
            while y < rect.maxY {
                cg.move(to: CGPoint(x: 0, y: y))
                cg.addLine(to: CGPoint(x: rect.maxX, y: y))
                y += step
            }
            cg.strokePath()
        case "dotted":
            var y: CGFloat = step
            while y < rect.maxY {
                var x: CGFloat = step
                while x < rect.maxX {
                    cg.fillEllipse(in: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6))
                    x += step
                }
                y += step
            }
        default:
            break
        }
        cg.restoreGState()
    }

    // MARK: - Notes appendix

    private static func makeAppendixPages(input: PDFExportInput, selectedPages: [Int]) -> [PDFPage] {
        let grouped: [(page: Int, items: [DocHighlight])] = selectedPages.compactMap { page in
            let list = (input.highlightsByPage[page] ?? []).filter {
                !$0.quote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || !$0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            return list.isEmpty ? nil : (page, list)
        }
        guard !grouped.isEmpty else { return [] }

        let pageSize = CGSize(width: 612, height: 792)
        let margin: CGFloat = 48
        let contentWidth = pageSize.width - margin * 2
        let bottomLimit = pageSize.height - margin

        let titleFont = UIFont.systemFont(ofSize: 18, weight: .bold)
        let pageHeaderFont = UIFont.systemFont(ofSize: 13, weight: .semibold)
        let quoteFont = UIFont.italicSystemFont(ofSize: 11)
        let noteFont = UIFont.systemFont(ofSize: 11.5, weight: .regular)

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: titleFont,
            .foregroundColor: UIColor.black, // ink-content: appendix heading ink on paper
        ]
        let pageHeaderAttrs: [NSAttributedString.Key: Any] = [
            .font: pageHeaderFont,
            .foregroundColor: UIColor(white: 0.2, alpha: 1), // ink-content: appendix page label ink on paper
        ]
        let quoteAttrs: [NSAttributedString.Key: Any] = [
            .font: quoteFont,
            .foregroundColor: UIColor(white: 0.3, alpha: 1), // ink-content: appendix quote ink on paper
        ]
        let noteAttrs: [NSAttributedString.Key: Any] = [
            .font: noteFont,
            .foregroundColor: UIColor.black, // ink-content: appendix note ink on paper
        ]

        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize))
        let data = renderer.pdfData { ctx in
            var y = margin
            func startNewPage() {
                ctx.beginPage()
                ctx.cgContext.setFillColor(UIColor.white.cgColor) // ink-content: appendix page paper background
                ctx.cgContext.fill(CGRect(origin: .zero, size: pageSize))
                y = margin
            }

            startNewPage()
            let heading = L10n.tr("Notes appendix") + (input.documentTitle.isEmpty ? "" : " — \(input.documentTitle)")
            let headingHeight = drawText(heading, attrs: titleAttrs, in: CGRect(x: margin, y: y, width: contentWidth, height: 120))
            y += headingHeight + 18

            for group in grouped {
                let pageLabel = input.pageLabels[group.page] ?? String(group.page + 1)
                let header = L10n.tr("Page \(pageLabel)")
                if y + 36 > bottomLimit { startNewPage() }
                let headerHeight = drawText(header, attrs: pageHeaderAttrs, in: CGRect(x: margin, y: y, width: contentWidth, height: 40))
                y += headerHeight + 8

                for item in group.items {
                    let quote = item.quote.trimmingCharacters(in: .whitespacesAndNewlines)
                    let note = item.note.trimmingCharacters(in: .whitespacesAndNewlines)
                    let quoteHeight = quote.isEmpty ? 0 : measureText("“\(quote)”", attrs: quoteAttrs, width: contentWidth - 14)
                    let noteHeight = note.isEmpty ? 0 : measureText(note, attrs: noteAttrs, width: contentWidth - 14)
                    let blockHeight = quoteHeight + noteHeight + (quote.isEmpty || note.isEmpty ? 6 : 12)

                    if y + blockHeight > bottomLimit { startNewPage() }

                    let barColor = InkColor(hex: item.color).map {
                        UIColor(red: $0.red, green: $0.green, blue: $0.blue, alpha: 1).cgColor // ink-content: highlight swatch bar in appendix
                    } ?? UIColor.systemYellow.cgColor // ink-content: default highlight swatch bar in appendix
                    ctx.cgContext.setFillColor(barColor)
                    ctx.cgContext.fill(CGRect(x: margin, y: y + 1, width: 3, height: max(12, blockHeight - 6)))

                    var itemY = y
                    if !quote.isEmpty {
                        itemY += drawText("“\(quote)”", attrs: quoteAttrs, in: CGRect(x: margin + 12, y: itemY, width: contentWidth - 12, height: quoteHeight + 6))
                        itemY += 4
                    }
                    if !note.isEmpty {
                        itemY += drawText(note, attrs: noteAttrs, in: CGRect(x: margin + 12, y: itemY, width: contentWidth - 12, height: noteHeight + 6))
                    }
                    y = itemY + 10
                }
                y += 8
            }
        }

        guard let doc = PDFDocument(data: data) else { return [] }
        return (0..<doc.pageCount).compactMap { doc.page(at: $0) }
    }

    private static func measureText(_ text: String, attrs: [NSAttributedString.Key: Any], width: CGFloat) -> CGFloat {
        let rect = (text as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attrs,
            context: nil
        )
        return ceil(rect.height)
    }

    @discardableResult
    private static func drawText(_ text: String, attrs: [NSAttributedString.Key: Any], in rect: CGRect) -> CGFloat {
        let height = measureText(text, attrs: attrs, width: rect.width)
        (text as NSString).draw(
            with: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: height),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attrs,
            context: nil
        )
        return height
    }
}
