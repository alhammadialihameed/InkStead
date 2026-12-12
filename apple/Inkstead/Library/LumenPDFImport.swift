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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                Text(verbatim: name).font(.headline).accessibilityAddTraits(.isHeader)
                Text(verbatim: recoverable
                     ? LumenImportStrings.tr("This PDF contains handwriting you can edit after import.")
                     : LumenImportStrings.tr("The original PDF stays unchanged. A notebook copy turns each page into an image. You lose text selection, links and interactive forms in the copy."))
                    .accessibilityIdentifier("import.pdf.explanation")
                ForEach(PDFImportChoice.choices(recoverable: recoverable), id: \.self) { choice in
                    InkButton(variant: choice == (recoverable ? .ink : .original) ? .primary : .secondary,
                              action: { choose(choice) }) {
                        Text(verbatim: choice.title).frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("import.pdf.\(choice)")
                }
                InkButton(LumenImportStrings.tr("Cancel"), variant: .quiet, role: .cancel) { choose(nil) }
            }
            .padding()
        }
    }
}
