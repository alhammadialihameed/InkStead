// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UniformTypeIdentifiers

/// The file types of M3: PDFs, EPUBs, and Office files that become PDFs (DOC-11).
enum DocumentFileTypes {
    /// Types Import accepts on top of the M2 ones.
    static var importable: [UTType] {
        var types: [UTType] = [.pdf, .epub]
        types.append(contentsOf: officeTypes)
        return types
    }

    /// Office and iWork types the system web view can lay out (DOC-11 method 1).
    static var officeTypes: [UTType] {
        let identifiers = [
            "org.openxmlformats.wordprocessingml.document",
            "org.openxmlformats.spreadsheetml.sheet",
            "org.openxmlformats.presentationml.presentation",
            "com.microsoft.word.doc",
            "com.microsoft.excel.xls",
            "com.microsoft.powerpoint.ppt",
            "com.apple.iwork.pages.sls-pages",
            "com.apple.iwork.numbers.sls-numbers",
            "com.apple.iwork.keynote.sls-keynote",
            "com.apple.iwork.pages.pages",
            "com.apple.iwork.numbers.numbers",
            "com.apple.iwork.keynote.key",
        ]
        var types = identifiers.compactMap { UTType($0) }
        types.append(.rtf)
        return types
    }

    /// Extensions converted to PDF on import.
    static let officeExtensions: Set<String> = [
        "docx", "xlsx", "pptx", "doc", "xls", "ppt", "rtf", "pages", "numbers", "key",
    ]

    /// OpenDocument files: no native route on iPad and no core route in the
    /// contract yet, so Import explains instead of converting.
    static let openDocumentExtensions: Set<String> = ["odt", "ods", "odp"]

    static func isOffice(_ url: URL) -> Bool {
        officeExtensions.contains(url.pathExtension.lowercased())
    }

    static func isOpenDocument(_ url: URL) -> Bool {
        openDocumentExtensions.contains(url.pathExtension.lowercased())
    }
}

/// Tells the core where the PDFium library sits in the app bundle.
///
/// The core loads PDFium at run time (pdfium-render). scripts/fetch-pdfium.sh
/// wraps the pinned prebuilt library as `PDFium.framework`, which the app
/// embeds; the core reads the path from `INKSTEAD_PDFIUM` before it falls
/// back to its own search (`@rpath/PDFium.framework/PDFium` and others).
enum PDFiumLocator {
    static let environmentKey = "INKSTEAD_PDFIUM"

    /// The library inside the embedded framework, when the build has one.
    static var libraryURL: URL? {
        guard let frameworks = Bundle.main.privateFrameworksURL else { return nil }
        let url = frameworks.appendingPathComponent("PDFium.framework/PDFium")
        return FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) ? url : nil
    }

    /// Sets the environment variable once, before the first library opens.
    static func export() {
        guard getenv(environmentKey) == nil, let url = libraryURL else { return }
        setenv(environmentKey, url.path(percentEncoded: false), 1)
    }
}
