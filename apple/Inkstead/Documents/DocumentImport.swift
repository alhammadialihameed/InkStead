// SPDX-License-Identifier: GPL-3.0-or-later

// Turning web pages (DOC-12) and Office files (DOC-11) into PDFs in the
// library, with a hidden web view that has its own empty session.

import CryptoKit
import PDFKit
import SwiftUI
import UIKit
import WebKit

// MARK: - Paper

enum PaperSize: String, CaseIterable, Identifiable {
    case a4, letter, longPage

    var id: String { rawValue }

    /// Letter in North America, A4 elsewhere (DOC-11 settings).
    static var forLocale: PaperSize {
        let letterRegions: Set<String> = ["US", "CA", "MX", "PH", "CL", "CO", "VE", "PR", "GT", "CR", "PA", "DO", "SV", "NI", "HN"]
        return letterRegions.contains(Locale.current.region?.identifier ?? "") ? .letter : .a4
    }

    /// The page in points; nil for one long page.
    var size: CGSize? {
        switch self {
        case .a4: CGSize(width: 595.28, height: 841.89)
        case .letter: CGSize(width: 612, height: 792)
        case .longPage: nil
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .a4: "A4"
        case .letter: "Letter"
        case .longPage: "One long page"
        }
    }
}

enum DocumentImportError: LocalizedError {
    case invalidAddress
    case needsSignIn
    case loadFailed
    case emptyResult
    case openDocument

    var errorDescription: String? {
        switch self {
        case .invalidAddress: L10n.tr("This is not a web address")
        case .needsSignIn: L10n.tr("This page asks you to sign in")
        case .loadFailed: L10n.tr("The page could not be loaded")
        case .emptyResult: L10n.tr("Nothing to save on this page")
        case .openDocument: L10n.tr("OpenDocument files can't be converted on this device yet. Save the file as .docx or PDF first.")
        }
    }
}

// MARK: - Hidden web view

/// Loads one page or file in a web view the user never sees, then prints it.
@MainActor
final class WebPDFRenderer: NSObject, WKNavigationDelegate {
    private let webView: WKWebView
    private var continuation: CheckedContinuation<Void, Error>?
    private var committed = false

    override init() {
        let configuration = WKWebViewConfiguration()
        // DOC-12: no cookies or logins from anywhere else, nothing kept.
        configuration.websiteDataStore = .nonPersistent()
        configuration.suppressesIncrementalRendering = true
        webView = WKWebView(frame: CGRect(x: -10_000, y: 0, width: 820, height: 1_100), configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        webView.isUserInteractionEnabled = false
        webView.alpha = 0.01
        // Some pages only lay out inside a window.
        Self.hostWindow?.addSubview(webView)
    }

    func close() {
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.removeFromSuperview()
    }

    private static var hostWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
    }

    var title: String? {
        let title = webView.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        return title?.isEmpty == false ? title : nil
    }

    /// Loads a web page; after 15 seconds whatever arrived counts (infinite scroll).
    func load(_ url: URL) async throws {
        try await wait { self.webView.load(URLRequest(url: url, timeoutInterval: 30)) }
    }

    /// Loads a local file, which the web view lays out natively (Office, iWork, RTF).
    func load(file url: URL) async throws {
        try await wait { self.webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent()) }
    }

    private func wait(_ start: @escaping () -> Void) async throws {
        committed = false
        let timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(15))
            guard let self, !Task.isCancelled else { return }
            self.finish(self.committed ? nil : DocumentImportError.loadFailed)
        }
        defer { timeout.cancel() }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            self.continuation = continuation
            start()
        }
        // Let late layout (web fonts, images) settle.
        try? await Task.sleep(for: .milliseconds(400))
    }

    private func finish(_ error: Error?) {
        guard let continuation else { return }
        self.continuation = nil
        if let error {
            continuation.resume(throwing: error)
        } else {
            continuation.resume()
        }
    }

    /// The page's HTML, for the core's reader view.
    func html() async -> String? {
        try? await webView.evaluateJavaScript("document.documentElement.outerHTML") as? String
    }

    /// The page as PDF: paginated with the print renderer, or one long page.
    func pdf(paper: PaperSize, margin: CGFloat = 36) async throws -> Data {
        guard let size = paper.size else {
            let configuration = WKPDFConfiguration()
            return try await webView.pdf(configuration: configuration)
        }
        // The web process lays the printed pages out in the background. Drawing
        // while that first job still runs gives blank pages on long pages
        // (Wikipedia), so draw again until the pages have text.
        var data = Data()
        for attempt in 0..<4 {
            if attempt > 0 { try? await Task.sleep(for: .milliseconds(750)) }
            data = try printed(paper: size, margin: margin)
            if Self.hasText(data) { return data }
        }
        // Still nothing: one long page, cut into sheets (vector, text kept;
        // note each sheet carries the whole page text layer, clipped).
        let long = try await webView.pdf(configuration: WKPDFConfiguration())
        if Self.hasText(long), let sheets = Self.sheets(from: long, paper: size, margin: margin) { return sheets }
        return data
    }

    private func printed(paper size: CGSize, margin: CGFloat) throws -> Data {
        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(webView.viewPrintFormatter(), startingAtPageAt: 0)
        let paperRect = CGRect(origin: .zero, size: size)
        let printable = paperRect.insetBy(dx: margin, dy: margin)
        renderer.setValue(NSValue(cgRect: paperRect), forKey: "paperRect")
        renderer.setValue(NSValue(cgRect: printable), forKey: "printableRect")
        let pages = renderer.numberOfPages
        guard pages > 0 else { throw DocumentImportError.emptyResult }
        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, paperRect, nil)
        renderer.prepare(forDrawingPages: NSRange(location: 0, length: pages))
        for page in 0..<pages {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: page, in: UIGraphicsGetPDFContextBounds())
        }
        UIGraphicsEndPDFContext()
        return data as Data
    }

    /// Whether any page of the PDF has text.
    static func hasText(_ data: Data) -> Bool {
        guard let document = PDFDocument(data: data) else { return false }
        for index in 0..<document.pageCount {
            if let text = document.page(at: index)?.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return true
            }
        }
        return false
    }

    /// Cuts tall PDF pages into sheets of `paper`, scaled to the printable width.
    static func sheets(from data: Data, paper: CGSize, margin: CGFloat) -> Data? {
        guard let provider = CGDataProvider(data: data as CFData), let source = CGPDFDocument(provider),
              source.numberOfPages > 0 else { return nil }
        let output = NSMutableData()
        var box = CGRect(origin: .zero, size: paper)
        guard let consumer = CGDataConsumer(data: output as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return nil }
        let printable = box.insetBy(dx: margin, dy: margin)
        for index in 1...source.numberOfPages {
            guard let page = source.page(at: index) else { continue }
            let rect = page.getBoxRect(.mediaBox)
            guard rect.width > 0, rect.height > 0 else { continue }
            let scale = printable.width / rect.width
            let sliceHeight = printable.height / scale
            // PDF space has y up: walk from the top of the source page down.
            var top = rect.maxY
            while top > rect.minY + 0.5 {
                context.beginPDFPage(nil)
                context.saveGState()
                context.clip(to: printable)
                context.translateBy(x: printable.minX, y: printable.maxY)
                context.scaleBy(x: scale, y: scale)
                context.translateBy(x: -rect.minX, y: -top)
                context.drawPDFPage(page)
                context.restoreGState()
                context.endPDFPage()
                top -= sliceHeight
            }
        }
        context.closePDF()
        return output as Data
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        committed = true
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        finish(nil)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(committed ? nil : DocumentImportError.loadFailed)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(DocumentImportError.loadFailed)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if navigationResponse.isForMainFrame, let http = navigationResponse.response as? HTTPURLResponse,
           http.statusCode == 401 || http.statusCode == 403 {
            finish(DocumentImportError.needsSignIn)
            return .cancel
        }
        return .allow
    }
}

// MARK: - Library

enum DocumentImporter {
    static let webFolderName = "Web"

    /// Writes `data` as `<stem>.pdf` in a fresh temporary folder.
    static func temporaryPDF(_ data: Data, stem: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(WebPageTitle.fileName(for: stem)).appendingPathExtension("pdf")
        try data.write(to: url, options: .atomic)
        return url
    }

    /// The "Web" folder at the root, created the first time.
    static func webFolder(in backend: LibraryBackend) throws -> String {
        if let entry = try? backend.item(webFolderName), entry.kind == .folder { return entry.path }
        return try backend.createFolder(in: "", name: webFolderName).path
    }

    /// DOC-12 full page: the site as it shows itself, laid out for print.
    @MainActor
    static func saveWebPage(_ address: String, paper: PaperSize, readerView: Bool, into folder: String? = nil, backend: LibraryBackend) async throws -> LibraryEntry {
        guard let url = normalizedURL(address) else { throw DocumentImportError.invalidAddress }
        let renderer = WebPDFRenderer()
        defer { renderer.close() }
        try await renderer.load(url)
        let targetFolder: String
        if let folder {
            targetFolder = folder
        } else {
            targetFolder = try webFolder(in: backend)
        }
        if readerView, let documents = backend.documents, let html = await renderer.html() {
            // Reader view goes through the core, which keeps the main text only.
            let urlString = url.absoluteString
            return try await Task.detached(priority: .userInitiated) {
                try documents.importWebPage(url: urlString, html: html, into: targetFolder)
            }.value
        }
        let data = try await renderer.pdf(paper: paper)
        let title = renderer.title ?? url.host() ?? L10n.tr("Web page")
        let html = await renderer.html()
        let page = html.map(WebPageMeta.init(html:)) ?? WebPageMeta()
        let meta = DocumentMeta.webSave(url: url, saved: Date(), page: page)
        return try await Task.detached(priority: .userInitiated) {
            let file = try temporaryPDF(data, stem: title)
            defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
            let entry = try backend.importFile(at: file.path(percentEncoded: false), into: targetFolder)
            // Where it came from goes in Title.pdf.md; the PDF is kept either way.
            try? backend.documents?.setDocumentMeta(entry.path, meta)
            return entry
        }.value
    }

    /// Saves a web page as a PDF and, when `alsoSaveMarkdown` is true, also saves a Markdown note in the same folder.
    @MainActor
    static func saveWebPageWithOptions(
        _ address: String, paper: PaperSize, alsoSaveMarkdown: Bool, into folder: String? = nil, backend: LibraryBackend
    ) async throws -> (pdf: LibraryEntry, note: LibraryEntry?) {
        guard let url = normalizedURL(address) else { throw DocumentImportError.invalidAddress }
        let targetFolder: String
        if let folder {
            targetFolder = folder
        } else {
            targetFolder = try webFolder(in: backend)
        }
        let renderer = WebPDFRenderer()
        defer { renderer.close() }
        try await renderer.load(url)
        let data = try await renderer.pdf(paper: paper)
        let title = renderer.title ?? url.host() ?? L10n.tr("Web page")
        let html = await renderer.html()
        let page = html.map(WebPageMeta.init(html:)) ?? WebPageMeta()
        let meta = DocumentMeta.webSave(url: url, saved: Date(), page: page)
        let pdfEntry = try await Task.detached(priority: .userInitiated) {
            let file = try temporaryPDF(data, stem: title)
            defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
            let entry = try backend.importFile(at: file.path(percentEncoded: false), into: targetFolder)
            try? backend.documents?.setDocumentMeta(entry.path, meta)
            return entry
        }.value

        guard alsoSaveMarkdown else { return (pdfEntry, nil) }

        if let noteEntry = try? await WebNoteSaver.save(address, into: targetFolder, backend: backend) {
            return (pdfEntry, noteEntry)
        }
        // Fallback when the core's reader fetch cannot extract or reach the page again: build Markdown from the rendered HTML.
        if let html, !html.isEmpty {
            let body = OfficeMarkdownExtractor.markdown(fromHTML: html, title: title, sourceURL: url.absoluteString)
            let noteEntry = try await Task.detached(priority: .userInitiated) {
                let note = try backend.createNote(in: targetFolder, title: title)
                let open = try backend.openNote(note.path)
                try open.setText(body)
                try open.save()
                return note
            }.value
            return (pdfEntry, noteEntry)
        }
        return (pdfEntry, nil)
    }

    /// DOC-11 method 1: the system lays out the Office file and prints it.
    @MainActor
    static func convertOffice(_ source: URL, into folder: String, paper: PaperSize, backend: LibraryBackend) async throws -> LibraryEntry {
        if DocumentFileTypes.isOpenDocument(source) { throw DocumentImportError.openDocument }
        // Work on a private copy: the picked file is security scoped.
        let work = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let copy = work.appendingPathComponent(source.lastPathComponent)
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        try FileManager.default.copyItem(at: source, to: copy)

        let renderer = WebPDFRenderer()
        defer { renderer.close() }
        try await renderer.load(file: copy)
        let data = try await renderer.pdf(paper: paper == .longPage ? .forLocale : paper)
        let stem = source.deletingPathExtension().lastPathComponent
        let meta = DocumentMeta.officeConversion(original: source.lastPathComponent)
        return try await Task.detached(priority: .userInitiated) {
            let file = try temporaryPDF(data, stem: stem)
            let entry = try backend.importFile(at: file.path(percentEncoded: false), into: folder)
            try? backend.documents?.setDocumentMeta(entry.path, meta)
            return entry
        }.value
    }

    /// Flow 4: converts an Office/RTF/Pages document into a readable Markdown note in the library via the core.
    @MainActor
    static func convertOfficeToMarkdown(_ source: URL, originalName: String? = nil, into folder: String, backend: LibraryBackend) async throws -> LibraryEntry {
        if DocumentFileTypes.isOpenDocument(source) { throw DocumentImportError.openDocument }
        let fileName = originalName ?? source.lastPathComponent
        let stem = URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent
        let work = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let copy = work.appendingPathComponent(fileName)
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        try FileManager.default.copyItem(at: source, to: copy)

        let markdown: String
        if let direct = OfficeMarkdownExtractor.extractDirectly(from: copy, title: stem) {
            markdown = direct
        } else {
            let renderer = WebPDFRenderer()
            defer { renderer.close() }
            try await renderer.load(file: copy)
            if let html = await renderer.html(), !html.isEmpty {
                markdown = OfficeMarkdownExtractor.markdown(fromHTML: html, title: stem)
            } else {
                throw DocumentImportError.emptyResult
            }
        }

        return try await Task.detached(priority: .userInitiated) {
            let note = try backend.createNote(in: folder, title: stem)
            let open = try backend.openNote(note.path)
            try open.setText(markdown)
            try open.save()
            return note
        }.value
    }

    /// Adds https:// when the scheme is missing; only http and https pages.
    static func normalizedURL(_ text: String) -> URL? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }
        if !text.lowercased().hasPrefix("http://"), !text.lowercased().hasPrefix("https://") {
            text = "https://" + text
        }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", let host = url.host(), host.contains(".") else { return nil }
        return url
    }
}

// MARK: - Office to Markdown & Duplicate PDF Detection

/// Flow 4: choice when importing Word, Pages, RTF, or other Office documents.
enum OfficeImportChoice: String, CaseIterable, Equatable {
    case pdf
    case markdown
}

/// Staged Office files awaiting the user's format choice ("A PDF to read and write on" or "A Markdown note").
struct OfficeImportPrompt: Identifiable, Equatable {
    struct StagedFile: Equatable {
        let originalName: String
        let stagedURL: URL
    }

    let id = UUID()
    let files: [StagedFile]
    let folder: String

    func cleanup() {
        for file in files {
            try? FileManager.default.removeItem(at: file.stagedURL.deletingLastPathComponent())
        }
    }
}

/// Pure text/HTML to Markdown extraction for Office documents and web fallbacks.
enum OfficeMarkdownExtractor {
    /// Extracts Markdown directly for formats readable without a web view (RTF, HTML, plain text).
    static func extractDirectly(from url: URL, title: String) -> String? {
        let ext = url.pathExtension.lowercased()
        guard let data = try? Data(contentsOf: url), !data.isEmpty else { return nil }
        switch ext {
        case "rtf":
            guard let attributed = try? NSAttributedString(
                data: data,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil
            ) else { return nil }
            return markdown(fromPlainText: attributed.string, title: title)
        case "html", "htm":
            guard let html = String(data: data, encoding: .utf8) else { return nil }
            return markdown(fromHTML: html, title: title)
        case "txt":
            guard let text = String(data: data, encoding: .utf8) else { return nil }
            return markdown(fromPlainText: text, title: title)
        default:
            return nil
        }
    }

    /// Converts rendered HTML (from WKWebView or a file) into clean, structured Markdown.
    static func markdown(fromHTML html: String, title: String, sourceURL: String? = nil) -> String {
        var text = html
        // Drop script and style blocks.
        text = replacing(pattern: #"(?is)<(script|style|noscript|head)[^>]*>.*?</\1>"#, in: text, with: "")
        // Headings h1..h6.
        for level in 1...6 {
            let hashes = String(repeating: "#", count: level)
            text = replacing(pattern: "(?is)<h\(level)[^>]*>(.*?)</h\(level)>", in: text, with: "\n\n\(hashes) $1\n\n")
        }
        // List items, paragraphs, line breaks, and block quotes.
        text = replacing(pattern: #"(?is)<li[^>]*>(.*?)</li>"#, in: text, with: "\n- $1")
        text = replacing(pattern: #"(?is)<blockquote[^>]*>(.*?)</blockquote>"#, in: text, with: "\n\n> $1\n\n")
        text = replacing(pattern: #"(?is)<br\s*/?>"#, in: text, with: "\n")
        text = replacing(pattern: #"(?is)</(p|div|tr|section|article|ul|ol)>"#, in: text, with: "\n\n")
        // Inline emphasis.
        text = replacing(pattern: #"(?is)<(strong|b)[^>]*>(.*?)</\1>"#, in: text, with: "**$2**")
        text = replacing(pattern: #"(?is)<(em|i)[^>]*>(.*?)</\1>"#, in: text, with: "*$2*")
        // Strip remaining tags and decode basic HTML entities.
        text = replacing(pattern: #"(?is)<[^>]+>"#, in: text, with: "")
        text = decodeEntities(text)
        return finalize(body: text, title: title, sourceURL: sourceURL)
    }

    /// Formats extracted plain text into a Markdown note with a title heading.
    static func markdown(fromPlainText text: String, title: String, sourceURL: String? = nil) -> String {
        finalize(body: text, title: title, sourceURL: sourceURL)
    }

    private static func finalize(body: String, title: String, sourceURL: String?) -> String {
        let normalized = body
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        var paragraphs: [String] = []
        var blankRun = 0
        for line in lines {
            if line.isEmpty {
                blankRun += 1
                if blankRun == 1, !paragraphs.isEmpty { paragraphs.append("") }
            } else {
                blankRun = 0
                paragraphs.append(line)
            }
        }
        while paragraphs.last == "" { paragraphs.removeLast() }
        let cleaned = paragraphs.joined(separator: "\n")

        var prefix = ""
        if let sourceURL, !sourceURL.isEmpty {
            prefix = "---\nsource: \(sourceURL)\n---\n\n"
        }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTitle.isEmpty, !cleaned.hasPrefix("# ") {
            return cleaned.isEmpty ? "\(prefix)# \(trimmedTitle)\n" : "\(prefix)# \(trimmedTitle)\n\n\(cleaned)\n"
        }
        return cleaned.isEmpty ? "\(prefix)# \(trimmedTitle)\n" : "\(prefix)\(cleaned)\n"
    }

    private static func replacing(pattern: String, in text: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }

    private static func decodeEntities(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
    }
}

/// Flow 4: detects when an imported PDF already exists in the library (by content hash, size, or filename).
enum DuplicatePDFDetector {
    enum MatchReason: Equatable {
        case contentHash
        case sameNameAndSize
        case sameNameInFolder
    }

    struct Match: Equatable {
        let existing: LibraryEntry
        let reason: MatchReason
    }

    static func isPDF(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "pdf"
    }

    static func sha256Hex(of url: URL) -> String? {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func fileSize(of url: URL) -> UInt64? {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey]), let size = values.fileSize else { return nil }
        return UInt64(max(0, size))
    }

    /// Checks whether `candidateURL` matches an existing PDF in `backend`.
    static func findMatch(for candidateURL: URL, in targetFolder: String, backend: LibraryBackend) -> Match? {
        guard isPDF(candidateURL) else { return nil }
        let candidateName = candidateURL.lastPathComponent.lowercased()
        let candidateStem = candidateURL.deletingPathExtension().lastPathComponent.lowercased()
        let candidateSize = fileSize(of: candidateURL)
        let candidateHash = sha256Hex(of: candidateURL)

        let pdfEntries = allPDFs(in: backend, folder: "")
        guard !pdfEntries.isEmpty else { return nil }

        // 1. Exact content hash match anywhere in the library.
        if let candidateHash {
            for entry in pdfEntries {
                guard let existingURL = backend.fileURL(for: entry.path) else { continue }
                if let candidateSize, let existingSize = fileSize(of: existingURL), existingSize != candidateSize {
                    continue
                }
                if sha256Hex(of: existingURL) == candidateHash {
                    return Match(existing: entry, reason: .contentHash)
                }
            }
        }

        // 2. Same filename and same byte size anywhere in the library.
        if let candidateSize {
            for entry in pdfEntries where matchesName(entry, fileName: candidateName, stem: candidateStem) {
                if let existingURL = backend.fileURL(for: entry.path), fileSize(of: existingURL) == candidateSize {
                    return Match(existing: entry, reason: .sameNameAndSize)
                }
            }
        }

        // 3. Same filename in the target folder (also covers stub backends without local fileURL).
        for entry in pdfEntries where LibraryPath.parent(entry.path) == targetFolder {
            if matchesName(entry, fileName: candidateName, stem: candidateStem) {
                return Match(existing: entry, reason: .sameNameInFolder)
            }
        }

        return nil
    }

    /// Generates a unique copy filename such as `"Report (copy).pdf"` or `"Report (copy 2).pdf"`.
    static func uniqueCopyName(for fileName: String, in folder: String, backend: LibraryBackend) -> String {
        let url = URL(fileURLWithPath: fileName)
        let stem = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension.isEmpty ? "pdf" : url.pathExtension
        let existingNames: Set<String> = Set(
            ((try? backend.listFolder(folder, sort: SortSpec())) ?? []).map { entry in
                URL(fileURLWithPath: entry.path).lastPathComponent.lowercased()
            }
        )
        let first = "\(stem) (copy).\(ext)"
        if !existingNames.contains(first.lowercased()) { return first }
        var index = 2
        while index < 1_000 {
            let candidate = "\(stem) (copy \(index)).\(ext)"
            if !existingNames.contains(candidate.lowercased()) { return candidate }
            index += 1
        }
        return "\(stem) (\(UUID().uuidString.prefix(6))).\(ext)"
    }

    private static func matchesName(_ entry: LibraryEntry, fileName: String, stem: String) -> Bool {
        let entryFile = URL(fileURLWithPath: entry.path).lastPathComponent.lowercased()
        return entryFile == fileName || entry.name.lowercased() == stem
    }

    private static func allPDFs(in backend: LibraryBackend, folder: String) -> [LibraryEntry] {
        guard let entries = try? backend.listFolder(folder, sort: SortSpec()) else { return [] }
        var result: [LibraryEntry] = []
        for entry in entries {
            if entry.kind == .folder {
                result.append(contentsOf: allPDFs(in: backend, folder: entry.path))
            } else if entry.kind == .file, entry.fileExtension == "pdf" {
                result.append(entry)
            }
        }
        return result
    }
}

/// Pending duplicate PDF awaiting the user's choice ("Open existing" or "Import a copy").
struct DuplicatePDFPrompt: Identifiable, Equatable {
    let id = UUID()
    let fileName: String
    let stagedURL: URL
    let targetFolder: String
    let existing: LibraryEntry
    let reason: DuplicatePDFDetector.MatchReason

    func cleanup() {
        try? FileManager.default.removeItem(at: stagedURL.deletingLastPathComponent())
    }
}

extension LibraryStore {
    /// Import with Flow 4 rules:
    /// - Goodnotes/Notability notebooks are converted (M8)
    /// - Office files ask whether to import as "A PDF to read and write on" or "A Markdown note"
    /// - OpenDocument files explain and keep the original
    /// - PDFs already in the library ask whether to open the existing file or "Import a copy"
    /// - All other files are copied directly.
    func importDocuments(_ urls: [URL], into folder: String) {
        let notebooks = urls.filter(NotebookFileTypes.isNotebook)
        if !notebooks.isEmpty { importNotebooks(notebooks, into: folder) }

        let openDocs = urls.filter(DocumentFileTypes.isOpenDocument)
        let office = urls.filter { DocumentFileTypes.isOffice($0) }
        let remaining = urls.filter { !office.contains($0) && !openDocs.contains($0) && !notebooks.contains($0) }

        if !openDocs.isEmpty {
            importFiles(openDocs, into: folder)
            errorMessage = DocumentImportError.openDocument.errorDescription
        }

        // Duplicate PDF detection before importing plain files.
        var directPlain: [URL] = []
        var duplicatePrompts: [DuplicatePDFPrompt] = []
        for url in remaining {
            if let backend, DuplicatePDFDetector.isPDF(url) {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let match = DuplicatePDFDetector.findMatch(for: url, in: folder, backend: backend),
                   let staged = Self.stageFile(url) {
                    duplicatePrompts.append(DuplicatePDFPrompt(
                        fileName: url.lastPathComponent,
                        stagedURL: staged,
                        targetFolder: folder,
                        existing: match.existing,
                        reason: match.reason
                    ))
                    continue
                }
            }
            directPlain.append(url)
        }
        if !directPlain.isEmpty { importFiles(directPlain, into: folder) }

        if !duplicatePrompts.isEmpty {
            duplicatePDFQueue.append(contentsOf: duplicatePrompts)
            if duplicatePDFPrompt == nil {
                duplicatePDFPrompt = duplicatePDFQueue.removeFirst()
            }
        }

        guard !office.isEmpty, backend != nil else { return }
        var stagedFiles: [OfficeImportPrompt.StagedFile] = []
        for url in office {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let staged = Self.stageFile(url) {
                stagedFiles.append(.init(originalName: url.lastPathComponent, stagedURL: staged))
            }
        }
        if !stagedFiles.isEmpty {
            officeImportPrompt = OfficeImportPrompt(files: stagedFiles, folder: folder)
        }
    }

    /// Runs the user's chosen Office import mode ("A PDF to read and write on" or "A Markdown note").
    func completeOfficeImport(_ prompt: OfficeImportPrompt, choice: OfficeImportChoice) {
        officeImportPrompt = nil
        guard let backend else {
            prompt.cleanup()
            return
        }
        Task { @MainActor in
            defer { prompt.cleanup() }
            var failed: [String] = []
            for file in prompt.files {
                do {
                    switch choice {
                    case .pdf:
                        _ = try await DocumentImporter.convertOffice(file.stagedURL, into: prompt.folder, paper: .forLocale, backend: backend)
                        // DOC-11: keep the original next to the PDF.
                        _ = try? backend.importFile(at: file.stagedURL.path(percentEncoded: false), into: prompt.folder)
                    case .markdown:
                        _ = try await DocumentImporter.convertOfficeToMarkdown(
                            file.stagedURL, originalName: file.originalName, into: prompt.folder, backend: backend
                        )
                    }
                } catch {
                    failed.append(file.originalName)
                }
            }
            changed()
            if !failed.isEmpty {
                errorMessage = choice == .pdf
                    ? L10n.tr("These files could not be converted to PDF: \(failed.joined(separator: ", "))")
                    : L10n.tr("These files could not be converted to Markdown: \(failed.joined(separator: ", "))")
            } else if choice == .pdf {
                show(L10n.tr("Converted to PDF. Layout may differ from the original."))
            } else {
                show(L10n.tr("Saved as a Markdown note."))
            }
        }
    }

    func cancelOfficeImport() {
        officeImportPrompt?.cleanup()
        officeImportPrompt = nil
    }

    func openExistingDuplicatePDF() {
        guard let prompt = duplicatePDFPrompt else { return }
        prompt.cleanup()
        duplicatePDFPrompt = nil
        advanceDuplicatePDFQueue()
        open(prompt.existing)
    }

    @discardableResult
    func importDuplicatePDFCopy() -> LibraryEntry? {
        guard let prompt = duplicatePDFPrompt else { return nil }
        duplicatePDFPrompt = nil
        defer {
            prompt.cleanup()
            advanceDuplicatePDFQueue()
        }
        guard let backend else { return nil }
        let uniqueName = DuplicatePDFDetector.uniqueCopyName(for: prompt.fileName, in: prompt.targetFolder, backend: backend)
        let renamedURL = prompt.stagedURL.deletingLastPathComponent().appendingPathComponent(uniqueName)
        do {
            if renamedURL != prompt.stagedURL {
                try FileManager.default.moveItem(at: prompt.stagedURL, to: renamedURL)
            }
            let entry = try backend.importFile(at: renamedURL.path(percentEncoded: false), into: prompt.targetFolder)
            changed()
            show(L10n.tr("Imported a copy."))
            return entry
        } catch {
            errorMessage = error.userMessage
            return nil
        }
    }

    func cancelDuplicatePDFImport() {
        duplicatePDFPrompt?.cleanup()
        duplicatePDFPrompt = nil
        advanceDuplicatePDFQueue()
    }

    private func advanceDuplicatePDFQueue() {
        if duplicatePDFPrompt == nil, !duplicatePDFQueue.isEmpty {
            duplicatePDFPrompt = duplicatePDFQueue.removeFirst()
        }
    }

    private static func stageFile(_ url: URL) -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let dest = dir.appendingPathComponent(url.lastPathComponent)
            try FileManager.default.copyItem(at: url, to: dest)
            return dest
        } catch {
            return nil
        }
    }
}

// MARK: - Office import choice sheet

/// Flow 4: asks how to import Word, Pages, or other Office documents.
struct OfficeImportChoiceSheet: View {
    let prompt: OfficeImportPrompt
    let onImport: (OfficeImportChoice) -> Void
    let onCancel: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var choice: OfficeImportChoice = .pdf

    private var subtitle: String {
        if prompt.files.count == 1, let first = prompt.files.first {
            return first.originalName
        }
        return L10n.tr("\(prompt.files.count) Office files")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(verbatim: subtitle)
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .listRowBackground(colors.surfaceRaised)

                Section {
                    InkChoiceCards(selection: $choice, choices: [
                        InkChoice(
                            OfficeImportChoice.pdf,
                            Text("A PDF to read and write on"),
                            line: Text("Keeps the layout so you can highlight and write on the pages.")
                        ),
                        InkChoice(
                            OfficeImportChoice.markdown,
                            Text("A Markdown note"),
                            line: Text("Turns the text and headings into an editable note.")
                        ),
                    ])
                    .accessibilityIdentifier("office.importChoice")
                } header: {
                    Text("Import as")
                }
                .listRowBackground(colors.surfaceRaised)
            }
            .scrollContentBackground(.hidden)
            .background(colors.surface)
            .navigationTitle(Text("Import Office document"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel", action: onCancel)
                        .accessibilityIdentifier("office.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton("Import") { onImport(choice) }
                        .accessibilityIdentifier("office.import")
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Web page sheet

/// "Save this web page" (DOC-16, design f4-m12 "Save a web page"): the address, then Save as note (clean, searchable
/// text with its pictures) or Save as PDF (keeps how the page looks, DOC-12), and Remember my choice. From the library's
/// New › Web page the address is typed or pasted here; with `address` given it shows as the design's subtitle.
struct WebPageImportSheet: View {
    var address: String? = nil
    var folder: String? = nil
    var onSaved: (LibraryEntry) -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var typed = ""
    @State private var choice: WebSaveChoice = WebSaveChoice.remembered() ?? .note
    @State private var alsoSaveMarkdown = WebSaveChoice.rememberedAlsoMarkdown()
    @State private var remember = WebSaveChoice.remembered() != nil
    @State private var saving = false
    @State private var failure: String?
    @FocusState private var focused: Bool

    private var target: String { address ?? typed }

    var body: some View {
        NavigationStack {
            Group {
                if typeSize.isAccessibilitySize {
                    // At the accessibility sizes a plain scrolling column: in the Form's rows the field, the choices'
                    // titles and lines were cut off at the largest size (M12h iPhone, en and ar). Same parts, same ids.
                    ScrollView {
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                            addressField
                            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                                choiceCards
                                if choice == .pdf { alsoMarkdownRow }
                                rememberRow
                                cookiesNote
                                    .font(.footnote)
                                    .foregroundStyle(colors.onSurfaceMuted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if let failure { failureText(failure) }
                        }
                        .padding(Tokens.Spacing.s4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    // The rows and the footer in the theme's colors: the system's row fill and footer gray under the
                    // theme's text failed contrast (b11 iPhone, Arabic: "Remember my choice" and the cookies note).
                    Form {
                        Section { addressField }
                            .listRowBackground(colors.surfaceRaised)
                        Section {
                            choiceCards
                            if choice == .pdf { alsoMarkdownRow }
                            rememberRow
                        } footer: {
                            cookiesNote
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                        .listRowBackground(colors.surfaceRaised)
                        if let failure {
                            Section { failureText(failure) }
                                .listRowBackground(colors.surfaceRaised)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(colors.surface)
            .disabled(saving)
            .navigationTitle(Text("Save this web page"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel") { dismiss() }
                        .largeToolbarLabel(Text("Cancel"))
                }
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView()
                    } else {
                        InkBarButton("Save", action: save)
                            .disabled(DocumentImporter.normalizedURL(target) == nil)
                            .accessibilityIdentifier("web.save")
                            .largeToolbarLabel(Text("Save"))
                    }
                }
            }
            // Not at the accessibility sizes: the keyboard would cover most of the sheet, the choices and Remember my
            // choice with it; the field is one tap away.
            .onAppear { if address == nil, !typeSize.isAccessibilitySize { focused = true } }
        }
        // At the accessibility sizes half a screen, with the keyboard up, holds only the address: the whole height,
        // so the choices and Remember my choice are in reach (M12f, largest text).
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        // An iPad's form sheet ignores the detents: at the accessibility sizes it held the address and one choice, and
        // Remember my choice stayed out of reach (M12g iPad, Arabic). The page size there.
        .modifier(WebPageSheetSize(large: typeSize.isAccessibilitySize))
    }

    @ViewBuilder
    private var addressField: some View {
        if let address {
            Text(verbatim: WebNoteText.shown(address))
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityIdentifier("web.address")
        } else {
            InkTextField(Text("Web address"), text: $typed, prompt: Text(verbatim: "https://"), leftToRight: true, focus: $focused)
                .keyboardType(.URL)
                .textContentType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .onSubmit(save)
                .accessibilityIdentifier("web.address")
        }
    }

    private var choiceCards: some View {
        InkChoiceCards(selection: $choice, choices: [
            InkChoice(WebSaveChoice.note, Text("Save as note"), line: Text("Clean, searchable text with its pictures")),
            InkChoice(WebSaveChoice.pdf, Text("Save as PDF"), line: Text("Keeps how the page looks")),
        ])
        .accessibilityIdentifier("web.choice")
    }

    private var alsoMarkdownRow: some View {
        InkToggle(isOn: $alsoSaveMarkdown) {
            Text("Also save as a Markdown note")
                .foregroundStyle(colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityIdentifier("web.alsoMarkdown")
    }

    /// The checkbox draws no label of its own: the words beside it toggle it too.
    private var rememberRow: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            InkCheckbox(isOn: $remember, label: Text("Remember my choice"))
                .accessibilityIdentifier("web.remember")
            InkTapArea { remember.toggle() } label: {
                Text("Remember my choice")
                    .foregroundStyle(colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityHidden(true)
        }
    }

    private var cookiesNote: Text {
        Text("The page opens without your browser's cookies or logins.")
    }

    private func failureText(_ failure: String) -> some View {
        Text(verbatim: failure)
            .foregroundStyle(colors.danger)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("web.failure")
    }

    /// The person's own Save: the only time the page is fetched.
    private func save() {
        guard !saving, let backend = store.backend, DocumentImporter.normalizedURL(target) != nil else { return }
        saving = true
        failure = nil
        WebSaveChoice.remember(remember ? choice : nil)
        WebSaveChoice.rememberAlsoMarkdown(remember && choice == .pdf && alsoSaveMarkdown)
        let address = target
        let targetFolder = folder
        let saveAlsoNote = alsoSaveMarkdown
        Task { @MainActor in
            do {
                let entry: LibraryEntry
                switch choice {
                case .note:
                    entry = try await WebNoteSaver.save(address, into: targetFolder, backend: backend)
                case .pdf:
                    // "Keeps how the page looks": the full page, on the paper size of the device's region.
                    let saved = try await DocumentImporter.saveWebPageWithOptions(
                        address, paper: PaperSize.forLocale, alsoSaveMarkdown: saveAlsoNote, into: targetFolder, backend: backend
                    )
                    entry = saved.pdf
                    if saved.note != nil {
                        store.show(L10n.tr("Saved as PDF and Markdown note."))
                    }
                }
                saving = false
                store.changed()
                onSaved(entry)
                dismiss()
            } catch {
                saving = false
                switch WebNoteText.failure("\(error) \(error.userMessage)") {
                case .noReadablePart where choice == .note:
                    // Mostly script or pictures: the PDF keeps it.
                    choice = .pdf
                    failure = L10n.tr("This page has no text to keep as a note. Save it as a PDF instead.")
                case .offline where choice == .note:
                    try? await WebNoteSaver.keepForLater(address, into: targetFolder, backend: backend)
                    store.show(L10n.tr("No connection. The page is saved as a note once you're online."))
                    dismiss()
                default:
                    failure = error.userMessage
                }
            }
        }
    }
}

/// The web page sheet's size on an iPad: a form sheet, a page sheet at the accessibility text sizes. Only on an iPad:
/// on an iPhone a sheet is the screen's width anyway, and with the sizing the choices were clipped at the largest text
/// size (M12h iPhone: "Save as note" and its line cut off; none in M12f, before the sizing came in).
struct WebPageSheetSize: ViewModifier {
    let large: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if large, UIDevice.current.userInterfaceIdiom == .pad {
            content.presentationSizing(.page)
        } else {
            content
        }
    }
}
