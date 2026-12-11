// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// The design review of the Markdown editor (#1116): the open task's words, wiki-links in right-to-left lines, the
/// reading page's directions and its tasks. These hold with and without the Lumen flag.
final class MarkdownReviewFixesTests: XCTestCase {
    private func styled(_ text: String, _ spans: [MarkdownSpan]) -> NSTextStorage {
        let storage = NSTextStorage(string: text)
        MarkdownStyler.style(storage, spans: spans, mode: .live, cursorLine: nil, theme: MarkdownTheme(colors: Tokens.light))
        return storage
    }

    private func same(_ a: UIColor?, _ b: UIColor) -> Bool {
        guard let a else { return false }
        var c1: (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0), c2 = c1
        a.getRed(&c1.0, green: &c1.1, blue: &c1.2, alpha: &c1.3)
        b.getRed(&c2.0, green: &c2.1, blue: &c2.2, alpha: &c2.3)
        return abs(c1.0 - c2.0) < 0.01 && abs(c1.1 - c2.1) < 0.01 && abs(c1.2 - c2.2) < 0.01
    }

    func testAnOpenTaskHasOnlyItsBoxInTheAccent() {
        let text = "[ ] Measure each length"
        let storage = styled(text, [MarkdownSpan(start: 0, end: (text as NSString).length, kind: .taskOpen, level: 0)])
        let theme = MarkdownTheme(colors: Tokens.light)
        XCTAssertTrue(same(storage.attribute(.foregroundColor, at: 1, effectiveRange: nil) as? UIColor, theme.accent))
        XCTAssertTrue(same(storage.attribute(.foregroundColor, at: 6, effectiveRange: nil) as? UIColor, theme.text),
                      "the task's words read as a link")
    }

    func testTheTaskBoxIsItsFirstThreeCharacters() {
        let text = "[ ] Step" as NSString
        XCTAssertEqual(MarkdownStyler.taskBox(NSRange(location: 0, length: text.length), in: text), NSRange(location: 0, length: 3))
        let other = "Step" as NSString
        XCTAssertEqual(MarkdownStyler.taskBox(NSRange(location: 0, length: 4), in: other), NSRange(location: 0, length: 4))
    }

    func testAWikiLinkIsOneRunInItsOwnDirection() {
        let text = "راجع [[Simple harmonic motion]] اليوم"
        let ns = text as NSString
        let link = ns.range(of: "[[Simple harmonic motion]]")
        let storage = styled(text, [MarkdownSpan(start: link.location, end: NSMaxRange(link), kind: .wikilink, level: 0)])
        let value = storage.attribute(.writingDirection, at: link.location, effectiveRange: nil) as? [NSNumber]
        XCTAssertEqual(value?.first?.intValue, NSWritingDirection.leftToRight.rawValue)
        XCTAssertNil(storage.attribute(.writingDirection, at: 0, effectiveRange: nil), "only the link is one run")

        let arabic = "[[ملاحظات المحاضرة]]"
        let arabicStorage = styled(arabic, [MarkdownSpan(start: 0, end: (arabic as NSString).length, kind: .wikilink, level: 0)])
        let arabicValue = arabicStorage.attribute(.writingDirection, at: 0, effectiveRange: nil) as? [NSNumber]
        XCTAssertEqual(arabicValue?.first?.intValue, NSWritingDirection.rightToLeft.rawValue)
    }

    func testEachReadingBlockTakesItsOwnDirection() {
        let html = #"<p><a class="tag">#فيزياء</a></p><ul><li class="task-list-item"><input type="checkbox"> x</li></ul><pre><code>&lt;p&gt;</code></pre><h2 dir="rtl">t</h2>"#
        let page = ReadingPage.autoDirection(html)
        XCTAssertTrue(page.contains(#"<p dir="auto">"#))
        XCTAssertTrue(page.contains(#"<li dir="auto" class="task-list-item">"#))
        XCTAssertTrue(page.contains(#"<h2 dir="rtl">"#), "a block with its own direction keeps it")
        XCTAssertTrue(page.contains("&lt;p&gt;"), "escaped code is not touched")
        XCTAssertFalse(page.contains("<pre dir"), "code keeps its own left to right")
        let document = ReadingPage.document(body: html, colors: Tokens.light, rightToLeft: true)
        XCTAssertTrue(document.contains(#"<html dir="rtl">"#), "a block without a strong letter takes the app's direction")
    }

    func testReadingTasksHangAndTheirBoxesUseTheTokens() {
        let css = ReadingPage.css(Tokens.light)
        XCTAssertTrue(css.contains("text-indent: -1.5em"), "a wrapped task line starts under the box")
        XCTAssertTrue(css.contains("appearance: none"), "WebKit's pale disabled checkbox")
        XCTAssertTrue(css.contains("input[type=checkbox]:checked"))
        XCTAssertTrue(ReadingPage.checkmark(Tokens.light.onAccent).hasPrefix("data:image/svg+xml"))
    }
}
