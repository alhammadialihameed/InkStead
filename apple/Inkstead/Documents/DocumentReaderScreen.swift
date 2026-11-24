// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import os
import SwiftUI

/// Opens a PDF or EPUB from the library full screen (DOC-01, DOC-08).
struct DocumentReaderScreen: View {
    let path: String
    let library: LibraryBackend
    /// The place the document was opened from, named on Back.
    var origin: String?
    /// A position from another device ("Continue", SYN-11): a page index for PDFs.
    var startPosition: String?
    let onClose: () -> Void

    var body: some View {
        switch DocumentKind(fileName: path) {
        case .epub:
            EpubReaderScreen(path: path, library: library, origin: origin, onClose: onClose)
        default:
            PDFReaderScreen(path: path, library: library, origin: origin, startPosition: startPosition, onClose: onClose)
        }
    }
}

/// Loads the PDF: the core document for annotations and PDFKit's for display.
struct PDFReaderScreen: View {
    let path: String
    let library: LibraryBackend
    var origin: String?
    var startPosition: String?
    let onClose: () -> Void

    @State private var model: PDFReaderModel?
    @State private var failure: String?
    @State private var locked: PDFDocument?
    @State private var password = ""
    @State private var wrongPassword = false

    @Environment(\.inkColors) private var colors

    private var backTitle: Text { origin.map { Text(verbatim: $0) } ?? Text("Back") }

    var body: some View {
        Group {
            if let model {
                PDFReaderView(
                    model: model, backTitle: backTitle,
                    startPage: model.startPage(requested: startPosition), onClose: close
                )
            } else if let locked {
                passwordPrompt(locked)
            } else if failure != nil {
                // What went wrong and what to do, in words; the error itself goes to the log, never
                // on screen (it named the core's types and a missing library's search paths).
                ContentUnavailableView {
                    Label("This file can't be opened", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Inkstead can't read this file. If it opens in another app, import a fresh copy.")
                } actions: {
                    Button(action: onClose) { backTitle }
                }
                .background(colors.surface)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(colors.surface)
            }
        }
        .task { await open() }
    }

    private func open() async {
        guard model == nil, failure == nil, locked == nil else { return }
        let library = library
        let path = path
        let result: Result<(DocumentBackend, PDFDocument), Error> = await Task.detached(priority: .userInitiated) {
            do {
                guard let documents = library.documents else { throw DocumentError.unsupported }
                let backend = try documents.openDocument(path)
                let pdf = PDFReaderScreen.displayDocument(library: library, path: path)
                return .success((backend, pdf))
            } catch {
                return .failure(error)
            }
        }.value
        switch result {
        case .success(let (backend, pdf)):
            if pdf.isLocked {
                locked = pdf
                pendingBackend = backend
            } else {
                start(backend: backend, pdf: pdf)
            }
        case .failure(let error):
            Self.log.error("PDF did not open: \(error.userMessage, privacy: .private)")
            failure = error.userMessage
        }
    }

    @State private var pendingBackend: DocumentBackend?
    private static let log = Logger(subsystem: "org.inkstead.app", category: "documents")

    private func start(backend: DocumentBackend, pdf: PDFDocument) {
        let opened = PDFReaderModel(library: library, backend: backend, pdf: pdf)
        MarginPDFPage.register(opened.marginTable, for: pdf)
        opened.load()
        model = opened
    }

    /// PDFKit's document for the file, or the stub's blank pages.
    nonisolated static func displayDocument(library: LibraryBackend, path: String) -> PDFDocument {
        var document: PDFDocument?
        if let url = library.fileURL(for: path) {
            // From the URL, so PDFKit reads pages on demand (DOC-14).
            document = PDFDocument(url: url)
        }
        let result = document ?? PDFDocument(data: StubPDF.blankDocument()) ?? PDFDocument()
        // The delegate must be in place before PDFKit makes any page object.
        let delegate = MarginDocumentDelegate()
        objc_setAssociatedObject(result, &MarginDocumentDelegate.key, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        result.delegate = delegate
        return result
    }

    private func passwordPrompt(_ document: PDFDocument) -> some View {
        VStack(spacing: Tokens.Spacing.s4) {
            Image(systemName: "lock.doc")
                .font(.system(size: 44))
                .foregroundStyle(colors.onSurfaceMuted)
            Text("This PDF is protected with a password")
                .font(.headline)
                .foregroundStyle(colors.onSurface)
            SecureField("Password", text: $password)
                .textContentType(.password)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 320)
                .onSubmit { unlock(document) }
                .accessibilityIdentifier("pdf.password")
            if wrongPassword {
                Text("That password is not right")
                    .font(.footnote)
                    .foregroundStyle(colors.danger)
            }
            HStack {
                Button(action: onClose) { backTitle }
                    .buttonStyle(.inkSecondary)
                Button("Open") { unlock(document) }
                    .buttonStyle(.inkPrimary)
                    .disabled(password.isEmpty)
            }
        }
        .padding(Tokens.Spacing.s6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.surface)
    }

    private func unlock(_ document: PDFDocument) {
        guard document.unlock(withPassword: password), let backend = pendingBackend else {
            wrongPassword = true
            return
        }
        password = ""
        locked = nil
        pendingBackend = nil
        start(backend: backend, pdf: document)
    }

    private func close() {
        if let model {
            model.saveNow()
            MarginPDFPage.unregister(model.pdf)
        }
        onClose()
    }
}

enum DocumentError: LocalizedError {
    case unsupported

    var errorDescription: String? {
        L10n.tr("This version of Inkstead can't open documents")
    }
}

extension MarginDocumentDelegate {
    /// Keeps the delegate alive as long as its document; PDFKit holds it weakly.
    nonisolated(unsafe) static var key: UInt8 = 0
}
