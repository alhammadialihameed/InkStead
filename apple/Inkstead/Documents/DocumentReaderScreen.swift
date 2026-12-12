// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import os
import Security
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

/// Loads the PDF: the core document for annotations and PDFKit's for display. While it opens, and when it can't,
/// the title bar names the file (flow 4: opening, damaged, password).
struct PDFReaderScreen: View {
    let path: String
    let library: LibraryBackend
    var origin: String?
    var startPosition: String?
    let onClose: () -> Void

    @State private var model: PDFReaderModel?
    @State private var initialPage = 0
    @State private var failure: String?
    @State private var locked: PDFDocument?
    @State private var password = ""
    @State private var wrongPassword = false
    @State private var rememberPassword = false
    /// Bumped on a wrong password: the field shakes once.
    @State private var shakes = 0
    @FocusState private var passwordFocused: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion

    private var backTitle: Text { origin.map { Text(verbatim: $0) } ?? Text("Library") }
    private var fileName: String { LibraryPath.lastComponent(path) }

    var body: some View {
        Group {
            if let model {
                PDFReaderView(
                    model: model, backTitle: backTitle,
                    startPage: initialPage, onClose: close
                )
            } else {
                NavigationStack {
                    Group {
                        if let locked {
                            passwordPrompt(locked)
                        } else if failure != nil {
                            damaged
                        } else {
                            opening
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(colors.surfaceSunken)
                    .navigationBarTitleDisplayMode(.inline)
                    .navigationBarBackButtonHidden(true)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            DocBarButton(text: backTitle, id: "pdf.back", action: onClose) {
                                Image(systemName: "chevron.backward").font(.body.weight(.semibold))
                            }
                        }
                        ToolbarItem(placement: .principal) {
                            Text(verbatim: fileName)
                                .font(.headline)
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(1)
                                .accessibilityAddTraits(.isHeader)
                                .accessibilityIdentifier("pdf.state.title")
                        }
                    }
                }
            }
        }
        .task { await open() }
    }

    // MARK: Opening

    /// The page as a quiet shape while the file opens (`pdf-loading`).
    private var opening: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                .fill(colors.surface)
                .aspectRatio(0.77, contentMode: .fit)
                .padding(Tokens.Spacing.s6)
                .redacted(reason: .placeholder)
                .accessibilityHidden(true)
            VStack(spacing: Tokens.Spacing.s2) {
                Text("Opening \(fileName)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                ProgressView()
                    .tint(colors.accent)
            }
            .padding(Tokens.Spacing.s4)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
            .padding(.bottom, Tokens.Spacing.s8)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.updatesFrequently)
            .accessibilityIdentifier("pdf.opening")
        }
    }

    // MARK: Damaged

    /// What went wrong and what to do, in words; the error itself goes to the log, never on screen (it named the
    /// core's types and a missing library's search paths). Try again opens it again (`pdf-damaged`).
    private var damaged: some View {
        let notesFile = (try? library.item(path + ".md")) != nil ? fileName + ".md" : nil
        let reason = Text("The file is damaged: Inkstead couldn't read its list of pages.")
        return ContentUnavailableView {
            Label { Text("\(fileName) can't be opened") } icon: { Image(systemName: "exclamationmark.triangle") }
                .accessibilityIdentifier("pdf.damaged")
        } description: {
            VStack(spacing: Tokens.Spacing.s2) {
                if let notesFile {
                    reason + Text(verbatim: " ") + Text("Notes you made on it before are safe in \(notesFile).")
                } else {
                    reason
                }
                Text("If you have the file somewhere else, import it again.")
            }
        } actions: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tokens.Spacing.s3) {
                    closeButton
                    tryAgainButton
                }
                // iPhone: full width, Try again first.
                VStack(spacing: Tokens.Spacing.s2) {
                    tryAgainButton.frame(maxWidth: .infinity)
                    closeButton.frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var closeButton: some View {
        InkButton("Close", variant: .secondary, action: onClose)
            .accessibilityIdentifier("pdf.state.close")
    }

    private var tryAgainButton: some View {
        InkButton("Try again") {
            failure = nil
            Task { await open() }
        }
        .accessibilityIdentifier("pdf.tryAgain")
    }

    // MARK: Opening the file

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
                // A password kept on this device opens it at once.
                if let saved = PDFPasswordKeychain.password(for: path) {
                    if pdf.unlock(withPassword: saved) {
                        await start(backend: backend, pdf: pdf)
                        return
                    }
                    PDFPasswordKeychain.set(nil, for: path)
                }
                locked = pdf
                pendingBackend = backend
            } else {
                await start(backend: backend, pdf: pdf)
            }
        case .failure(let error):
            Self.log.error("PDF did not open: \(error.userMessage, privacy: .private)")
            failure = error.userMessage
        }
    }

    @State private var pendingBackend: DocumentBackend?
    private static let log = Logger(subsystem: "org.inkstead.app", category: "documents")

    private func start(backend: DocumentBackend, pdf: PDFDocument) async {
        guard !pdf.isLocked, !Task.isCancelled else { return }
        let library = library
        let opening = await Task.detached(priority: .userInitiated) {
            PDFOpeningState(library: library, backend: backend)
        }.value
        guard !Task.isCancelled, !pdf.isLocked else { return }
        let opened = PDFReaderModel(library: library, backend: backend, pdf: pdf, opening: opening)
        initialPage = opened.startPage(requested: startPosition, readingPage: opening.readingPage)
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

    // MARK: Password

    /// `pdf-password`: the file's name, the field with Show password, Remember on this device (the keychain),
    /// Cancel and Open. A wrong password clears the field, keeps the focus and says what to check.
    private func passwordPrompt(_ document: PDFDocument) -> some View {
        ScrollView {
            VStack(spacing: Tokens.Spacing.s4) {
                Image(systemName: "lock.doc")
                    .font(.system(size: 44))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
                VStack(spacing: Tokens.Spacing.s2) {
                    Text("“\(fileName)” is locked")
                        .font(.headline)
                        .foregroundStyle(colors.onSurface)
                        .accessibilityAddTraits(.isHeader)
                    Text("Enter its password to open it. Ask the person who sent it if you don't have it.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .multilineTextAlignment(.center)
                InkTextField(
                    Text("Password"), text: $password,
                    error: wrongPassword ? Text("That password didn't work. Check caps lock and try again.") : nil,
                    kind: .password, leftToRight: true, focus: $passwordFocused
                )
                .textContentType(.password)
                .onSubmit { unlock(document) }
                .modifier(Shake(shakes: CGFloat(shakes)))
                .accessibilityIdentifier("pdf.password")
                InkToggle("Remember on this device", isOn: $rememberPassword)
                    .accessibilityIdentifier("pdf.password.remember")
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Tokens.Spacing.s3) {
                        cancelButton
                        openButton(document)
                    }
                    // iPhone: full width, Open first.
                    VStack(spacing: Tokens.Spacing.s2) {
                        openButton(document).frame(maxWidth: .infinity)
                        cancelButton.frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(maxWidth: 400)
            .padding(Tokens.Spacing.s6)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onAppear { passwordFocused = true }
        .onChange(of: password) { _, new in
            if !new.isEmpty, wrongPassword { wrongPassword = false }
        }
    }

    private var cancelButton: some View {
        InkButton("Cancel", variant: .secondary, action: onClose)
            .accessibilityIdentifier("pdf.password.cancel")
    }

    private func openButton(_ document: PDFDocument) -> some View {
        InkButton("Open") { unlock(document) }
            .disabled(password.isEmpty)
            .accessibilityIdentifier("pdf.password.open")
    }

    private func unlock(_ document: PDFDocument) {
        guard !password.isEmpty else { return }
        guard document.unlock(withPassword: password), let backend = pendingBackend else {
            wrongPassword = true
            password = ""
            passwordFocused = true
            if !(systemReduceMotion || appReduceMotion) {
                withInkAnimation(Tokens.Motion.popover) { shakes += 1 }
            }
            return
        }
        if rememberPassword { PDFPasswordKeychain.set(password, for: path) }
        password = ""
        locked = nil
        pendingBackend = nil
        Task { await start(backend: backend, pdf: document) }
    }

    private func close() {
        if let model {
            model.saveNow()
            MarginPDFPage.unregister(model.pdf)
        }
        onClose()
    }
}

/// One shake of the password field: three times 6 pt to the side and back.
private struct Shake: GeometryEffect {
    var shakes: CGFloat
    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(shakes * .pi * 6), y: 0))
    }
}

/// "Remember on this device": a PDF's password in the keychain, on this device only, by the file's path.
enum PDFPasswordKeychain {
    private static let service = "org.inkstead.pdf-password"

    private static func query(_ path: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: path,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
        ]
    }

    static func password(for path: String) -> String? {
        var q = query(path)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Replaces the password; nil removes it.
    static func set(_ password: String?, for path: String) {
        SecItemDelete(query(path) as CFDictionary)
        guard let password, !password.isEmpty, let data = password.data(using: .utf8) else { return }
        var q = query(path)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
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
