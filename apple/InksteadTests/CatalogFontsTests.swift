// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// More fonts on the iPad and iPhone (docs/spec/tools/fonts.md): a kept family registers once and text that
/// names its id shows in it (T3); a name that isn't kept falls back to the system font.
final class CatalogFontsTests: XCTestCase {
    func testAKeptFamilyShowsInTextThatNamesIt() throws {
        let source = try XCTUnwrap(Bundle.main.url(forResource: "Caveat-Medium", withExtension: "ttf"))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("fonts-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let copy = folder.appendingPathComponent("Hand-Regular.ttf")
        try FileManager.default.copyItem(at: source, to: copy)
        let kept = InkKeptFont(id: "test-hand", name: "Test Hand", size: 1,
                               files: [InkKeptFontFile(style: "regular", path: copy.path)], used: true)
        CatalogFonts.register([kept])
        XCTAssertTrue(CatalogFonts.isRegistered("test-hand"))
        XCTAssertEqual(CatalogFonts.register([kept]), [], "registered once")
        let font = try XCTUnwrap(CatalogFonts.font(id: "test-hand", size: 17))
        XCTAssertEqual(font.fontName, "Caveat-Medium")
        XCTAssertEqual(TextBoxLayout.font(name: "test-hand", size: 17).fontName, "Caveat-Medium")
        // Bold falls back to the regular file.
        XCTAssertEqual(CatalogFonts.font(id: "test-hand", size: 17, weight: .bold)?.fontName, "Caveat-Medium")
        // Not kept: the system font.
        XCTAssertNil(CatalogFonts.font(id: "not-kept", size: 17))
        XCTAssertEqual(TextBoxLayout.font(name: "not-kept", size: 17).familyName, UIFont.systemFont(ofSize: 17).familyName)
    }
}
