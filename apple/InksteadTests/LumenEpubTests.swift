// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// The ePub reader in the Lumen design: behind its own flag (off by default, so the reader stays as it was, and on with
/// -lumen.all), the title's second line, the progress bar's width, the page colours' order, the right-to-left demo
/// book, the pieces build, and the area's strings are in English, Dutch and Arabic.
@MainActor
final class LumenEpubTests: XCTestCase {
    private let suiteName = "LumenEpubTests"

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testTheFlagIsOffByDefaultAndOnWithEverything() throws {
        let suite = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        XCTAssertEqual(LumenArea.epub.key, "lumen.epub")
        let flags = LumenFlags(defaults: suite, savedValues: [:], allOn: false)
        XCTAssertFalse(flags.epub, "flag off: the reader as it was")
        flags.set(.epub, true)
        XCTAssertTrue(flags.epub)
        XCTAssertTrue(LumenFlags(defaults: suite, savedValues: [:], allOn: true).epub, "-lumen.all")
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [LumenArea.pdf.key: true], allOn: false).epub,
                       "the PDF flag leaves the ePub reader alone")
        XCTAssertFalse(LumenArea.epub.title.isEmpty)
    }

    func testTheTitlesSecondLineIsTheChapterThenTheAuthor() {
        XCTAssertEqual(LumenEpub.subtitle(chapter: "2 · The pendulum clock", author: "Mara Ellery"),
                       "2 · The pendulum clock · Mara Ellery")
        XCTAssertEqual(LumenEpub.subtitle(chapter: nil, author: "Mara Ellery"), "Mara Ellery")
        XCTAssertEqual(LumenEpub.subtitle(chapter: "Roots", author: "  "), "Roots")
        XCTAssertNil(LumenEpub.subtitle(chapter: nil, author: nil))
    }

    func testTheProgressBarAndThePageColoursFollowTheBoard() {
        XCTAssertEqual(LumenEpub.progressWidth(isNarrow: false), 520)
        XCTAssertEqual(LumenEpub.progressWidth(isNarrow: true), 330)
        XCTAssertEqual(LumenEpub.coverTitle("Letters from the sea.epub"), "Letters from the sea")
        XCTAssertEqual(LumenEpub.coverTitle("Timekeeping.EPUB"), "Timekeeping")
        XCTAssertEqual(LumenEpub.coverTitle("Notes"), "Notes")
        XCTAssertEqual(LumenEpubThemeOrder.themes, [.auto, .light, .sepia, .dark, .black])
        XCTAssertEqual(Set(LumenEpubThemeOrder.themes), Set(EpubTheme.allCases), "every page colour is offered")
    }

    func testTheArabicDemoBookReadsRightToLeft() throws {
        let book = DemoEpubArabic.book()
        XCTAssertGreaterThan(book.count, 1000)
        let text = String(decoding: book, as: UTF8.self)
        XCTAssertTrue(text.contains("page-progression-direction=\"rtl\""), "the spine does not go right to left")
        XCTAssertTrue(text.contains("<dc:language>ar</dc:language>"))
        XCTAssertTrue(text.hasPrefix("PK"), "not a zip")
    }

    func testReadingSizeUsesTheClampedReaderScale() {
        XCTAssertEqual(LumenEpub.textSize(1), L10n.number(16))
        XCTAssertEqual(LumenEpub.textSize(1.2), L10n.number(19))
        XCTAssertEqual(LumenEpub.textSize(5), L10n.number(48))
    }

    func testTheLumenPiecesBuild() {
        let colors = Tokens.Theme.current(.light).colors
        let views: [AnyView] = [
            AnyView(LumenEpubTitle(title: "A Short History of Timekeeping", subtitle: "1 · Shadows and water · Mara Ellery",
                                   centred: false, colors: colors)),
            AnyView(LumenEpubTitle(title: "رسائل من البحر", subtitle: nil, centred: true, colors: colors)),
            AnyView(LumenEpubProgressBar(progression: 0.41, rightToLeft: true, track: colors.outline, fill: colors.onSurface)
                .frame(width: 330, height: 20)),
            AnyView(LumenEpubHint(text: Text(verbatim: "Tap the middle of the page for controls")) {}),
            AnyView(LumenEpubThemeDot(name: Text(verbatim: "Sepia"), isOn: true, action: {}) { colors.surface }),
            AnyView(LumenEpubSettingsLabel(text: Text(verbatim: "Margins"))),
            AnyView(LumenEpubCover(title: "Letters from the sea", cover: nil, rightToLeft: true).frame(width: 104, height: 122)),
        ]
        for (index, view) in views.enumerated() {
            let host = UIHostingController(rootView: view.inkThemed())
            host.view.frame = CGRect(x: 0, y: 0, width: 390, height: 400)
            host.view.layoutIfNeeded()
            XCTAssertGreaterThan(host.sizeThatFits(in: CGSize(width: 390, height: CGFloat.infinity)).height, 0, "view \(index)")
        }
    }

    func testTheOwnStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Epub/LumenEpub.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        for key in ["Books", "Theme", "Text size %@", "Tight", "Normal", "Loose", "Narrow", "Medium", "Wide"] {
            let entry = try XCTUnwrap(strings[key], key)
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
    }
}
