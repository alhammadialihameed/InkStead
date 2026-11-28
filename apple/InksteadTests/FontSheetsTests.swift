// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// UI-27: the font menu and the catalog.
final class FontSheetsTests: XCTestCase {
    /// The menu's built-in fonts, in the design's order, by the names the text style keeps.
    func testTheBuiltInFontsComeFirstInTheirOrder() {
        XCTAssertEqual(FontOption.builtIn.map(\.id), ["system", "monospace", "handwriting"])
    }

    /// Older boxes name the same fonts differently; the menu marks them as these.
    func testOlderStyleNamesMeanTheSameFonts() {
        XCTAssertEqual(FontOption.normalized("mono"), "monospace")
        XCTAssertEqual(FontOption.normalized("caveat"), "handwriting")
        XCTAssertEqual(FontOption.normalized("fraunces"), "fraunces")
    }

    /// The fonts the library keeps, by name; a family whose files can't be read is still listed, in the system font.
    func testKeptFontsAreSortedByName() {
        let kept = [
            InkKeptFont(id: "nunito", name: "Nunito", size: 1, files: [], used: false),
            InkKeptFont(id: "fraunces", name: "Fraunces", size: 1, files: [], used: true),
        ]
        let options = FontOption.kept(kept)
        XCTAssertEqual(options.map(\.id), ["fraunces", "nunito"])
        XCTAssertNil(options[0].fontName)
    }

    func testAFamilyNotRegisteredHasNoPostScriptName() {
        XCTAssertNil(CatalogFonts.postScriptName(id: "not-a-kept-font"))
    }

    /// The catalog's group chips, as the design lists them, by the core's group ids.
    func testTheGroupsAreTheCoresIDs() {
        XCTAssertEqual(MoreFontsView.groups.map(\.id), ["", "serif", "sans", "mono", "arabic", "cjk"])
    }
}
