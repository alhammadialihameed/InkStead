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
            .appendingPathComponent("PDFium Locator Tests \(UUID().uuidString)", isDirectory: true)
        let framework = frameworks.appendingPathComponent("PDFium.framework", isDirectory: true)
        try FileManager.default.createDirectory(at: framework, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: frameworks) }

        XCTAssertNil(PDFiumLocator.library(in: nil))
        XCTAssertNil(PDFiumLocator.library(in: frameworks), "a build without PDFium has no path")
        var handedOffPaths: [String?] = []
        PDFiumLocator.handOffLibraryPath(in: frameworks) { handedOffPaths.append($0) }
        let library = framework.appendingPathComponent("PDFium")
        try Data().write(to: library)
        PDFiumLocator.handOffLibraryPath(in: frameworks) { handedOffPaths.append($0) }
        XCTAssertEqual(handedOffPaths, [nil, library.path(percentEncoded: false)])
    }

    func testAValueSetFromOutsideIsTakenAway() {
        setenv(PDFiumLocator.environmentKey, "/tmp/elsewhere/PDFium", 1)
        defer { unsetenv(PDFiumLocator.environmentKey) }
        PDFiumLocator.dropOutsideValue()
        XCTAssertNil(getenv(PDFiumLocator.environmentKey))
    }

    #if canImport(InksteadCore)
    /// Checks the explicit path separately from the image the loader selects.
    func testTheLoadedPDFiumIsTheOneInTheApp() throws {
        let frameworks = Bundle.main.privateFrameworksURL
        guard let own = PDFiumLocator.library(in: frameworks) else { throw XCTSkip("this build has no PDFium") }
        var handedOffPaths: [String?] = []
        PDFiumLocator.handOffLibraryPath(in: frameworks) { handedOffPaths.append($0) }
        XCTAssertEqual(handedOffPaths, [own.path(percentEncoded: false)])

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
