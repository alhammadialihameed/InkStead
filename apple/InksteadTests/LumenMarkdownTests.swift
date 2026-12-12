// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// The Lumen chrome of the Markdown editor: behind its own flag (off by default, so the editor stays as it was), its
/// reading type only with the flag, the struck words of a checked task, the strike's time, and its own strings.
@MainActor
final class LumenMarkdownTests: XCTestCase {
    func testPanelHeaderReservesASeparateCloseRowAtAccessibilitySizes() {
        XCTAssertFalse(NoteInfoPanel.stacksPanelHeader(lumen: false, size: .accessibility5))
        XCTAssertFalse(NoteInfoPanel.stacksPanelHeader(lumen: true, size: .xxxLarge))
        XCTAssertTrue(NoteInfoPanel.stacksPanelHeader(lumen: true, size: .accessibility1))
        XCTAssertTrue(NoteInfoPanel.stacksPanelHeader(lumen: true, size: .accessibility5))
    }

    private let suiteName = "LumenMarkdownTests"

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testNewPropertyNamesCannotOverwriteAnExistingRowOrInjectYaml() {
        let properties = [PropertyEntry(key: "course", value: "Physics")]
        for key in ["", "course", "one: two", "one\ntwo", "#comment"] {
            XCTAssertFalse(LumenPropertyEditor.validName(key, existing: properties))
        }
        for key in ["due-date", "jaar_2", "المادة"] {
            XCTAssertTrue(LumenPropertyEditor.validName(key, existing: properties))
        }
    }

    func testTheFlagIsOffByDefault() throws {
        let suite = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let flags = LumenFlags(defaults: suite, savedValues: [:], allOn: false)
        XCTAssertFalse(flags.markdown, "the Markdown editor keeps its look until the flag is on")
        flags.set(.markdown, true)
        XCTAssertTrue(flags.markdown)
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [LumenArea.shell.key: true], allOn: false).markdown,
                       "another area's flag leaves the editor alone")
    }

    func testLiveUsesScaledSansTypeWithoutAFontChoice() {
        var theme = MarkdownTheme(colors: Tokens.light, scale: 1.5)
        theme.lumen = true
        XCTAssertEqual(theme.bodyFont(.live), UIFont.systemFont(ofSize: 25.5))
        XCTAssertEqual(theme.headingFont(level: 1, mode: .live), UIFont.systemFont(ofSize: 51, weight: .bold))
        XCTAssertEqual(theme.headingFont(level: 2, mode: .live).pointSize, 33.15, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(theme.headingLineHeight(level: 1, mode: .live), theme.headingFont(level: 1, mode: .live).lineHeight)
    }

    func testLivePreservesExplicitFontsIncludingArabic() {
        for name in ["serif", "monospace", "naskh", "sans-arabic"] {
            var classic = MarkdownTheme(colors: Tokens.light)
            classic.bodyFamily = name
            var lumen = classic
            lumen.lumen = true
            XCTAssertEqual(lumen.bodyFont(.live), classic.bodyFont(.live))
            XCTAssertEqual(lumen.headingFont(level: 1, mode: .live), classic.headingFont(level: 1, mode: .live))
            XCTAssertEqual(lumen.headingLineHeight(level: 1, mode: .live), classic.headingLineHeight(level: 1, mode: .live))
        }
    }

    func testClassicLiveAndNonLiveModesKeepTheirFonts() {
        let classic = MarkdownTheme(colors: Tokens.light)
        XCTAssertEqual(classic.bodyFont(.live), ReadingFont.uiFont(size: Tokens.TypeSize.mdBody, weight: .regular))
        XCTAssertEqual(classic.headingFont(level: 1, mode: .live), ReadingFont.uiFont(size: Tokens.TypeSize.mdH1, weight: .semibold))
        var lumen = classic
        lumen.lumen = true
        for mode in [MarkdownMode.source, .reading] {
            XCTAssertEqual(lumen.bodyFont(mode), classic.bodyFont(mode))
            XCTAssertEqual(lumen.headingFont(level: 1, mode: mode), classic.headingFont(level: 1, mode: mode))
        }
    }

    func testTheReadingTypeChangesOnlyWithTheFlag() {
        let classic = ReadingPage.document(body: "<p>x</p>", colors: Tokens.light, rightToLeft: false)
        let lumen = ReadingPage.document(body: "<p>x</p>", colors: Tokens.light, rightToLeft: false, lumen: true)
        XCTAssertFalse(classic.contains("line-through"), "without the flag the page is as before")
        XCTAssertTrue(lumen.contains("line-through"), "checked tasks are struck through")
        XCTAssertTrue(lumen.contains("line-height: 1.7"), "the board's looser reading lines")
        XCTAssertTrue(lumen.contains("\(Int(Tokens.TypeSize.mdBody) + 2)px"), "the reading face two points larger")
        XCTAssertTrue(lumen.hasPrefix(classic.prefix(200)), "the Lumen sheet only adds to the base one")
    }

    func testTheStruckWordsAreTheTaskWithoutItsBox() {
        let text = "- [x] Buy milk\n- [ ] Bake\n" as NSString
        // The core's task span starts at the box and runs to the end of the line.
        let span = NSRange(location: 2, length: 13)
        let words = MarkdownStyler.doneTaskWords(span, in: text)
        XCTAssertEqual(text.substring(with: words), "Buy milk")
        XCTAssertEqual(MarkdownStyler.doneTaskWords(NSRange(location: 2, length: 3), in: text).length, 0, "a bare box has no words")
        let arabic = "- [x] اشترِ الحليب" as NSString
        XCTAssertEqual(arabic.substring(with: MarkdownStyler.doneTaskWords(NSRange(location: 2, length: arabic.length - 2), in: arabic)),
                       "اشترِ الحليب")
    }

    func testTheStrikeTakesTheBoardsTime() {
        XCTAssertGreaterThanOrEqual(LumenMarkdown.strikeDuration, 0.25)
        XCTAssertLessThanOrEqual(LumenMarkdown.strikeDuration, 0.32)
    }

    func testTheStylerStrikesCheckedTasksOnlyWithTheFlag() {
        let text = "- [x] Buy milk"
        let span = MarkdownSpan(start: 2, end: (text as NSString).length, kind: .taskDone, level: 0)
        for strikes in [false, true] {
            let storage = NSTextStorage(string: text)
            var theme = MarkdownTheme(colors: Tokens.light)
            theme.lumen = strikes
            MarkdownStyler.style(storage, spans: [span], mode: .live, cursorLine: nil, theme: theme)
            let strike = storage.attribute(.strikethroughStyle, at: 8, effectiveRange: nil) as? Int
            XCTAssertEqual(strike != nil, strikes, "strikes: \(strikes)")
            XCTAssertNil(storage.attribute(.strikethroughStyle, at: 3, effectiveRange: nil), "the box is not struck")
        }
    }

    func testItsStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Markdown/LumenMarkdown.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
    }
}
