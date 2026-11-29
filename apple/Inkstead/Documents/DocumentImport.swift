// SPDX-License-Identifier: GPL-3.0-or-later

// Turning web pages (DOC-12) and Office files (DOC-11) into PDFs in the
// library, with a hidden web view that has its own empty session.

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
    static func saveWebPage(_ address: String, paper: PaperSize, readerView: Bool, backend: LibraryBackend) async throws -> LibraryEntry {
        guard let url = normalizedURL(address) else { throw DocumentImportError.invalidAddress }
        let renderer = WebPDFRenderer()
        defer { renderer.close() }
        try await renderer.load(url)
        if readerView, let documents = backend.documents, let html = await renderer.html() {
            // Reader view goes through the core, which keeps the main text only.
            let folder = try webFolder(in: backend)
            let urlString = url.absoluteString
            return try await Task.detached(priority: .userInitiated) {
                try documents.importWebPage(url: urlString, html: html, into: folder)
            }.value
        }
        let data = try await renderer.pdf(paper: paper)
        let title = renderer.title ?? url.host() ?? L10n.tr("Web page")
        let page = await renderer.html().map(WebPageMeta.init(html:)) ?? WebPageMeta()
        let meta = DocumentMeta.webSave(url: url, saved: Date(), page: page)
        return try await Task.detached(priority: .userInitiated) {
            let file = try temporaryPDF(data, stem: title)
            defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
            let folder = try webFolder(in: backend)
            let entry = try backend.importFile(at: file.path(percentEncoded: false), into: folder)
            // Where it came from goes in Title.pdf.md; the PDF is kept either way.
            try? backend.documents?.setDocumentMeta(entry.path, meta)
            return entry
        }.value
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

extension LibraryStore {
    /// Import with M3 rules: Office files become PDFs (the original is kept
    /// next to it), OpenDocument files are explained, Goodnotes and
    /// Notability notebooks are converted (M8), the rest is copied.
    func importDocuments(_ urls: [URL], into folder: String) {
        let notebooks = urls.filter(NotebookFileTypes.isNotebook)
        if !notebooks.isEmpty { importNotebooks(notebooks, into: folder) }
        let office = urls.filter { DocumentFileTypes.isOffice($0) || DocumentFileTypes.isOpenDocument($0) }
        let plain = urls.filter { !office.contains($0) && !notebooks.contains($0) }
        if !plain.isEmpty { importFiles(plain, into: folder) }
        guard !office.isEmpty, let backend else { return }
        Task { @MainActor in
            var failed: [String] = []
            var openDocument = false
            for url in office {
                do {
                    _ = try await DocumentImporter.convertOffice(url, into: folder, paper: .forLocale, backend: backend)
                    // DOC-11: keep the original next to the PDF.
                    importFiles([url], into: folder)
                } catch DocumentImportError.openDocument {
                    openDocument = true
                    importFiles([url], into: folder)
                } catch {
                    failed.append(url.lastPathComponent)
                    importFiles([url], into: folder)
                }
            }
            changed()
            if openDocument {
                errorMessage = DocumentImportError.openDocument.errorDescription
            } else if !failed.isEmpty {
                errorMessage = L10n.tr("These files could not be converted to PDF: \(failed.joined(separator: ", "))")
            } else {
                show(L10n.tr("Converted to PDF. Layout may differ from the original."))
            }
        }
    }
}

// MARK: - Web page sheet

/// "Save this web page" (DOC-16, design f4-m12 "Save a web page"): the address, then Save as note (clean, searchable
/// text with its pictures) or Save as PDF (keeps how the page looks, DOC-12), and Remember my choice. From the library's
/// New › Web page the address is typed or pasted here; with `address` given it shows as the design's subtitle.
struct WebPageImportSheet: View {
    var address: String? = nil
    var onSaved: (LibraryEntry) -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var typed = ""
    @State private var choice: WebSaveChoice = WebSaveChoice.remembered() ?? .note
    @State private var remember = WebSaveChoice.remembered() != nil
    @State private var saving = false
    @State private var failure: String?
    /// Flow 4 `docs-webpage`, the owner's kept rows: with Save as PDF, a Markdown note of the page as well.
    @AppStorage("web.alsoNote") private var alsoNote = false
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
                                if choice == .pdf { alsoNoteRow }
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
                            if choice == .pdf { alsoNoteRow }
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

    private var alsoNoteRow: some View {
        InkToggle(isOn: $alsoNote) { Text(keptDoc: "Also save as a Markdown note") }
            .accessibilityIdentifier("web.alsoNote")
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
        let address = target
        Task { @MainActor in
            do {
                let entry: LibraryEntry
                switch choice {
                case .note:
                    entry = try await WebNoteSaver.save(address, backend: backend)
                case .pdf:
                    // "Keeps how the page looks": the full page, on the paper size of the device's region.
                    entry = try await DocumentImporter.saveWebPage(address, paper: PaperSize.forLocale, readerView: false, backend: backend)
                    // The note as well, when asked; the PDF is saved either way.
                    if alsoNote {
                        do {
                            _ = try await WebNoteSaver.save(address, backend: backend)
                        } catch {
                            store.show(KeptDocsL10n.tr("The PDF is saved. The note couldn't be made."))
                        }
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
                    try? await WebNoteSaver.keepForLater(address, backend: backend)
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
