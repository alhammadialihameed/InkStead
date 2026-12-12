// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
#if canImport(InksteadCore)
import InksteadCore
#endif

enum PDFImportResult {
    case file(LibraryEntry)
    case notebook(NotebookImportReport)
}

enum PDFImportChoice: Hashable, Sendable {
    case original, ink, notebook

    static func choices(recoverable: Bool) -> [Self] {
        recoverable ? [.ink, .original] : [.original, .notebook]
    }

    var title: String {
        switch self {
        case .original: LumenImportStrings.tr("Open as PDF")
        case .ink: LumenImportStrings.tr("Import editable ink")
        case .notebook: LumenImportStrings.tr("Make a notebook")
        }
    }

    var detail: String {
        switch self {
        case .original: LumenImportStrings.tr("Keep the text and links in the PDF.")
        case .ink: LumenImportStrings.tr("Edit the original pen strokes.")
        case .notebook: LumenImportStrings.tr("Write on images of the pages and add new pages.")
        }
    }

    // The FFI exposes these conversion limits as InvalidArgument details.
    static func failureMessage(_ error: Error) -> String {
        #if canImport(InksteadCore)
        if case InksteadError.InvalidArgument(let detail) = error {
            switch detail {
            case "invalid argument: PDF does not allow copying":
                return LumenImportStrings.tr("This PDF does not allow copying. Open it as a PDF instead.")
            case "invalid argument: PDF backgrounds exceed 128 MiB":
                return LumenImportStrings.tr("This PDF is too large to copy into a notebook. Try a smaller PDF.")
            case "invalid argument: no PDF pages available":
                return LumenImportStrings.tr("There are no pages to copy in this PDF.")
            default: break
            }
        }
        #endif
        return error.userMessage
    }

    static func recoverable(at path: String) throws -> Bool {
        #if canImport(InksteadCore)
        try pdfHasRecoverableInk(source: path)
        #else
        throw CocoaError(.featureUnsupported)
        #endif
    }

    func convert(path: String, parent: String, library: LibraryBackend, choices: ImportChoices) throws -> NotebookImportReport {
        #if canImport(InksteadCore)
        guard let backend = library as? CoreLibraryBackend else { throw CocoaError(.featureUnsupported) }
        switch self {
        case .ink:
            var options = choices
            options.keepInk = true
            return try backend.importPDFExport(at: path, into: parent, choices: options)
        case .notebook:
            return try NotebookImportReport(backend.library.importPdfNotebook(source: path, parent: parent))
        case .original:
            throw CocoaError(.featureUnsupported)
        }
        #else
        throw CocoaError(.featureUnsupported)
        #endif
    }
}

struct PDFImportPrompt: View {
    let name: String
    let recoverable: Bool
    let choose: (PDFImportChoice?) -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let wide = sizeClass == .regular && !typeSize.isAccessibilitySize
        let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: Tokens.Spacing.s4))
                          : AnyLayout(VStackLayout(spacing: Tokens.Spacing.s3))
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                Text(verbatim: name).font(.headline).accessibilityAddTraits(.isHeader)
                Text(verbatim: recoverable
                     ? LumenImportStrings.tr("This PDF contains handwriting you can edit after import.")
                     : LumenImportStrings.tr("The original PDF stays unchanged. A notebook copy turns each page into an image. You lose text selection, links and interactive forms in the copy."))
                    .accessibilityIdentifier("import.pdf.explanation")
                layout {
                    ForEach(PDFImportChoice.choices(recoverable: recoverable), id: \.self) { choice in
                        InkTapArea { choose(choice) } label: {
                            card(choice, wide: wide)
                        }
                        .accessibilityIdentifier("import.pdf.\(choice)")
                    }
                }
                InkButton(LumenImportStrings.tr("Cancel"), variant: .quiet, role: .cancel) { choose(nil) }
            }
            .padding(Tokens.Spacing.s4)
            .frame(maxWidth: 680)
        }
        .frame(maxWidth: .infinity)
        .background(colors.surfaceSunken)
    }

    private func card(_ choice: PDFImportChoice, wide: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let layout = wide ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s4))
                          : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
        return layout {
            Image(systemName: choice == .original ? "doc.richtext" : choice == .ink ? "pencil.line" : "book.closed")
                .font(wide ? .largeTitle : .title2)
                .foregroundStyle(colors.accent)
                .frame(width: wide ? 76 : 50, height: wide ? 96 : 64)
                .background(colors.accentContainer, in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                Text(verbatim: choice.title).font(.headline).foregroundStyle(colors.onSurface)
                Text(verbatim: choice.detail).font(.callout).foregroundStyle(colors.onSurfaceMuted)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Tokens.Spacing.s4)
        .frame(maxWidth: .infinity, minHeight: wide ? 234 : nil, alignment: .topLeading)
        .background(colors.surfaceRaised, in: shape)
        .overlay(shape.strokeBorder(colors.outline, lineWidth: 1))
        .contentShape(shape)
    }
}
