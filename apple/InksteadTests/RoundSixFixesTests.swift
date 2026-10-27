// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// M6 follow-up fixes: inline `$...$` formulas are drawn as pictures in live
/// view (MD-13), and calendar.txt headings keep the Gregorian date next to
/// the Hijri one.
@MainActor
final class RoundSixFixesTests: XCTestCase {
    // MARK: Inline formulas

    func testInlineFormulaStripsTheDollarSigns() {
        XCTAssertEqual(MarkdownStyler.inlineFormula("$x^2$"), "x^2")
        XCTAssertEqual(MarkdownStyler.inlineFormula("$ e^{i\\pi} $"), "e^{i\\pi}")
        XCTAssertNil(MarkdownStyler.inlineFormula("$$x$$"))
        XCTAssertNil(MarkdownStyler.inlineFormula("$ $"))
        XCTAssertNil(MarkdownStyler.inlineFormula("x"))
    }

    private let text = "Title\nEuler: $e^{i\\pi}+1=0$ and $x^2$ inline.\nLast"

    private func mathSpans(in text: String) -> [MarkdownSpan] {
        let ns = text as NSString
        var spans: [MarkdownSpan] = []
        let regex = try! NSRegularExpression(pattern: #"\$[^$]+\$"#)
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            spans.append(MarkdownSpan(start: m.range.location, end: NSMaxRange(m.range), kind: .math, level: 0))
        }
        return spans
    }

    private func style(mode: MarkdownMode = .live, cursorAt: Int?, enabled: Bool = true,
                       sizes: [String: CGSize] = [:]) -> (NSTextStorage, [InlineMathPlacement]) {
        let storage = NSTextStorage(string: text)
        let ns = text as NSString
        let cursorLine = cursorAt.map { MarkdownText.lineRange(in: ns, at: $0) }
        let result = MarkdownStyler.style(storage, spans: mathSpans(in: text), mode: mode, cursorLine: cursorLine,
                                          theme: MarkdownTheme(colors: Tokens.light), blocks: nil,
                                          inlineMath: InlineMathInput(enabled: enabled, sizes: sizes))
        return (storage, result.inlineMath)
    }

    func testFormulasOffTheCursorLineAreHiddenWithRoomForThePicture() {
        let (storage, placements) = style(cursorAt: 0, sizes: ["x^2": CGSize(width: 21, height: 20)])
        XCTAssertEqual(placements.map(\.formula), ["e^{i\\pi}+1=0", "x^2"])
        // The source stays one to one.
        XCTAssertEqual(storage.string, text)
        let second = placements[1].range
        XCTAssertEqual((text as NSString).substring(with: second), "$x^2$")
        XCTAssertEqual(storage.attribute(.kern, at: second.location, effectiveRange: nil) as? CGFloat, 21)
        XCTAssertEqual(storage.attribute(.foregroundColor, at: second.location + 1, effectiveRange: nil) as? UIColor, .clear)
        // A formula without a picture yet gets an estimated width.
        let first = storage.attribute(.kern, at: placements[0].range.location, effectiveRange: nil) as? CGFloat
        XCTAssertGreaterThan(first ?? 0, 0)
    }

    func testFormulasOnTheCursorLineShowTheirSource() {
        let lineStart = ("Title\n" as NSString).length
        let (storage, placements) = style(cursorAt: lineStart + 3)
        XCTAssertTrue(placements.isEmpty)
        XCTAssertNil(storage.attribute(.kern, at: lineStart + 7, effectiveRange: nil))
    }

    func testSourceModeAndTheSettingKeepTheSource() {
        XCTAssertTrue(style(mode: .source, cursorAt: 0).1.isEmpty)
        XCTAssertTrue(style(cursorAt: 0, enabled: false).1.isEmpty)
    }

    // MARK: Slides

    /// `%% ... %%` comments on a slide are its speaker notes, which the
    /// presenter view shows from `SlideEntry.notes`.
    func testSlideCommentsBecomeSpeakerNotes() throws {
        try XCTSkipUnless(CoreBridge.isLinked, "needs the linked core")
        let folder = FileManager.default.temporaryDirectory.appending(path: "slides-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let knowledge = try XCTUnwrap(library.knowledge)
        let text = "# One\n\nFirst slide\n\n%% Say hello first %%\n\n---\n\n# Two\n\nSecond\n"
        let deck = try knowledge.slides(notePath: "Deck.md", text: text)
        XCTAssertEqual(deck.slides.count, 2)
        XCTAssertTrue(deck.slides[0].notes.contains("Say hello first"), deck.slides[0].notes)
        XCTAssertFalse(deck.slides[0].html.contains("Say hello first"))
    }

    // MARK: Calendar headings

    func testHeadingKeepsTheGregorianDateNextToHijri() {
        let today = DayString.today
        let date = TaskDates.date(today)
        XCTAssertEqual(TaskDates.heading(today, withDate: true), KL.tr("Today") + " · " + date)
        XCTAssertEqual(TaskDates.heading(today, withDate: false), KL.tr("Today"))
        let tomorrow = DayString.adding(days: 1, to: today)
        XCTAssertEqual(TaskDates.heading(tomorrow, withDate: true), KL.tr("Tomorrow") + " · " + TaskDates.date(tomorrow))
        // A day further away already shows its date; it isn't repeated.
        let later = DayString.adding(days: 10, to: today)
        XCTAssertEqual(TaskDates.heading(later, withDate: true), TaskDates.date(later))
        XCTAssertFalse(date.isEmpty)
        XCTAssertNotEqual(date, today)
    }
}
