// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Round 4 fixes: paragraph direction in mixed ePubs (1) and the ePub page
/// theme (3). The highlight sheet height (2) is layout only.
@MainActor
final class RoundFourFixesTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName = ""

    override func setUp() {
        suiteName = "inkstead-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
    }

    // MARK: 1. Bidi

    func testBlocksTakeTheirDirectionFromTheirFirstStrongCharacter() {
        XCTAssertTrue(EpubBidi.css.contains("unicode-bidi: plaintext"))
        for element in ["p", "li", "h1", "h6", "blockquote", "div"] {
            XCTAssertTrue(EpubBidi.css.contains(element + ","), element)
        }
        // The book's own direction and page progression are left alone.
        XCTAssertFalse(EpubBidi.css.contains("direction:"))
        XCTAssertTrue(EpubBidi.script.contains(EpubBidi.css))
        XCTAssertTrue(EpubBidi.script.contains("inkstead-bidi"), "added once per chapter")
    }

    // MARK: 3. Theme

    func testAutoFollowsTheAppAndThePagesInDarkThemeSetting() {
        XCTAssertEqual(EpubTheme.auto.resolved(appDark: false, darkPages: false), .light)
        XCTAssertEqual(EpubTheme.auto.resolved(appDark: false, darkPages: true), .light)
        XCTAssertEqual(EpubTheme.auto.resolved(appDark: true, darkPages: false), .light, "Paper: the page stays white")
        XCTAssertEqual(EpubTheme.auto.resolved(appDark: true, darkPages: true), .dark, "Tinted")
    }

    func testAnExplicitPickAlwaysWins() {
        for theme in EpubTheme.allCases where theme != .auto {
            for dark in [false, true] {
                for tinted in [false, true] {
                    XCTAssertEqual(theme.resolved(appDark: dark, darkPages: tinted), theme)
                }
            }
        }
    }

    func testTheTintedPageUsesTheDarkPagesTokens() {
        XCTAssertEqual(EpubTheme.dark.pageHex, 0x25292A)
        XCTAssertEqual(EpubTheme.dark.textHex, 0xECECEC, "rule 1 for black text")
        XCTAssertGreaterThanOrEqual(EpubTint.contrast(EpubTheme.dark.textHex, EpubTheme.dark.pageHex), 7)
        XCTAssertEqual(EpubTint.neutralInk(lightness: 1), 0x25292A)
        XCTAssertEqual(EpubTheme.black.pageHex, 0x000000)
        XCTAssertEqual(EpubTheme.light.pageHex, 0xFFFFFF)
    }

    func testHighlightsAreDimmedOnTheTintedPageOnly() {
        XCTAssertEqual(EpubTheme.light.highlightAlpha, 0.38, accuracy: 0.0001)
        XCTAssertEqual(EpubTheme.black.highlightAlpha, 0.38, accuracy: 0.0001)
        XCTAssertEqual(EpubTheme.dark.highlightAlpha, 0.38 * 0.62, accuracy: 0.0001)
    }

    func testNoPickMeansAuto() {
        XCTAssertEqual(EpubReaderModel.storedTheme(book: "epub.book.a.epub", defaults: defaults), .auto)
    }

    func testOldThemeValuesWereNoPickAndAreDropped() {
        // Older builds wrote these whenever the text size changed.
        defaults.set("dark", forKey: "epub.theme")
        defaults.set("light", forKey: "epub.book.a.epub.theme")
        XCTAssertEqual(EpubReaderModel.storedTheme(book: "epub.book.a.epub", defaults: defaults), .auto)
        XCTAssertNil(defaults.object(forKey: "epub.theme"))
        XCTAssertNil(defaults.object(forKey: "epub.book.a.epub.theme"))
    }

    func testAPickForTheBookWinsOverTheDefaultPick() {
        defaults.set("sepia", forKey: "epub.themeChoice")
        XCTAssertEqual(EpubReaderModel.storedTheme(book: "epub.book.a.epub", defaults: defaults), .sepia)
        defaults.set("black", forKey: "epub.book.a.epub.themeChoice")
        XCTAssertEqual(EpubReaderModel.storedTheme(book: "epub.book.a.epub", defaults: defaults), .black)
    }
}
