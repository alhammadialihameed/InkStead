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

/// Where the PDFium library sits in the app bundle.
///
/// The core loads PDFium at run time (pdfium-render). scripts/fetch-pdfium.sh wraps the pinned prebuilt library as
/// `PDFium.framework`, which the app embeds; `CoreBridge` gives its path to the core before PDFium can load. Without
/// the framework there is no path, and the core falls back to its own search (`@rpath/PDFium.framework/PDFium` and
/// others).
enum PDFiumLocator {
    /// The environment variable the core also looks at. The app never uses it: see `dropOutsideValue`.
    static let environmentKey = "INKSTEAD_PDFIUM"

    /// The library inside `frameworks`, when it is there. Pure, for the tests.
    static func library(in frameworks: URL?) -> URL? {
        guard let url = frameworks?.appendingPathComponent("PDFium.framework/PDFium") else { return nil }
        return FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) ? url : nil
    }

    /// Passes a filesystem path to the core, or nil when the framework is absent.
    static func handOffLibraryPath(in frameworks: URL?, to setLibraryPath: (String?) -> Void) {
        setLibraryPath(library(in: frameworks)?.path(percentEncoded: false))
    }

    /// Takes away a value set from outside the app. The core tries it after the app's own path, so without this it
    /// would still load when the app has no PDFium or its PDFium doesn't load.
    static func dropOutsideValue() {
        unsetenv(environmentKey)
    }
}
