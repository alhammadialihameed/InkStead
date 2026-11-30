// SPDX-License-Identifier: GPL-3.0-or-later

import MachO
import XCTest
@testable import Inkstead
#if canImport(InksteadCore)
import InksteadCore
#endif

/// The core gets the app's own PDFium, and a value set from outside the app never chooses the library.
final class PDFiumLocatorTests: XCTestCase {
    func testTheLibraryIsFoundOnlyInsideTheFramework() throws {
        let frameworks = FileManager.default.temporaryDirectory
            .appendingPathComponent("PDFiumLocatorTests-\(UUID().uuidString)", isDirectory: true)
        let framework = frameworks.appendingPathComponent("PDFium.framework", isDirectory: true)
        try FileManager.default.createDirectory(at: framework, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: frameworks) }

        XCTAssertNil(PDFiumLocator.library(in: nil))
        XCTAssertNil(PDFiumLocator.library(in: frameworks), "a build without PDFium has no path")
        let library = framework.appendingPathComponent("PDFium")
        try Data().write(to: library)
        XCTAssertEqual(PDFiumLocator.library(in: frameworks)?.path(percentEncoded: false),
                       library.path(percentEncoded: false))
    }

    func testAValueSetFromOutsideIsTakenAway() {
        setenv(PDFiumLocator.environmentKey, "/tmp/elsewhere/PDFium", 1)
        defer { unsetenv(PDFiumLocator.environmentKey) }
        PDFiumLocator.dropOutsideValue()
        XCTAssertNil(getenv(PDFiumLocator.environmentKey))
    }

    #if canImport(InksteadCore)
    /// With PDFium in the build, opening a library and then loading PDFium uses the one in the app's bundle and no
    /// other. This is the check that the path arrives: it looks at the libraries the process has loaded.
    func testTheLoadedPDFiumIsTheOneInTheApp() throws {
        guard let own = PDFiumLocator.libraryURL else { throw XCTSkip("this build has no PDFium") }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("PDFiumLocatorTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        XCTAssertTrue(pdfEngineAvailable(), "PDFium is in the app but did not load")

        let loaded = (0..<_dyld_image_count()).compactMap { index -> String? in
            guard let name = _dyld_get_image_name(index) else { return nil }
            let path = String(cString: name)
            return path.lowercased().hasSuffix("pdfium") || path.lowercased().contains("libpdfium") ? path : nil
        }
        XCTAssertEqual(loaded.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path },
                       [own.resolvingSymlinksInPath().path])
        withExtendedLifetime(library) {}
    }
    #endif
}
