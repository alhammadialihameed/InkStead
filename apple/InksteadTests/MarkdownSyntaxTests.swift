// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The editor's text helpers: links, formatting, list continuation, diffs
/// and search snippets.
final class MarkdownSyntaxTests: XCTestCase {
    private func apply(_ edit: MarkdownFormatting.Edit, to text: String) -> String {
        (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
    }

    // MARK: Wikilinks

    func testWikiLinkParts() throws {
        let link = try XCTUnwrap(WikiLink(source: "[[Courses/Cells#Membrane|the membrane]]"))
        XCTAssertEqual(link.target, "Courses/Cells")
        XCTAssertEqual(link.heading, "Membrane")
        XCTAssertEqual(link.alias, "the membrane")
        XCTAssertFalse(link.isEmbed)
        XCTAssertEqual(link.displayText, "the membrane")

        let embed = try XCTUnwrap(WikiLink(source: "![[photo.png|300]]"))
        XCTAssertTrue(embed.isEmbed)
        XCTAssertEqual(embed.target, "photo.png")

        let anchor = try XCTUnwrap(WikiLink(source: "[[#Summary]]"))
        XCTAssertEqual(anchor.target, "")
        XCTAssertEqual(anchor.heading, "Summary")
        XCTAssertNil(WikiLink(source: "[[]]"))
    }

    func testOpenWikilinkQuery() throws {
        let text = "See [[Cel" as NSString
        let open = try XCTUnwrap(MarkdownText.openWikilinkQuery(in: text, before: text.length))
        XCTAssertEqual(open.query, "Cel")
        XCTAssertEqual(open.start, 6)
        XCTAssertNil(MarkdownText.openWikilinkQuery(in: "See [[Cells]] now" as NSString, before: 17))
        // A selection past the end (UIKit reports it before the text changes).
        XCTAssertEqual(MarkdownText.openWikilinkQuery(in: text, before: text.length + 1)?.query, "Cel")
    }

    func testLines() {
        let text = "one\ntwo\n\nfour" as NSString
        XCTAssertEqual(MarkdownText.rangeOfLine(1, in: text), NSRange(location: 4, length: 3))
        XCTAssertEqual(MarkdownText.rangeOfLine(2, in: text), NSRange(location: 8, length: 0))
        XCTAssertNil(MarkdownText.rangeOfLine(9, in: text))
        XCTAssertEqual(MarkdownText.lineNumber(in: text, at: 10), 3)
    }

    // MARK: Formatting

    func testBoldWrapsAndUnwraps() {
        let text = "a word here"
        let bold = MarkdownFormatting.edit(.bold, text: text, selection: NSRange(location: 2, length: 4))
        let wrapped = apply(bold, to: text)
        XCTAssertEqual(wrapped, "a **word** here")
        XCTAssertEqual(bold.selection, NSRange(location: 4, length: 4))

        let unbold = MarkdownFormatting.edit(.bold, text: wrapped, selection: bold.selection)
        XCTAssertEqual(apply(unbold, to: wrapped), text)
    }

    func testEmptySelectionPutsTheCursorBetweenMarkers() {
        let edit = MarkdownFormatting.edit(.wikilink, text: "", selection: NSRange(location: 0, length: 0))
        XCTAssertEqual(edit.replacement, "[[]]")
        XCTAssertEqual(edit.selection, NSRange(location: 2, length: 0))
    }

    func testLinkSelectsTheURL() {
        let text = "Inkstead"
        let edit = MarkdownFormatting.edit(.link, text: text, selection: NSRange(location: 0, length: 8))
        let result = apply(edit, to: text)
        XCTAssertEqual(result, "[Inkstead](url)")
        XCTAssertEqual((result as NSString).substring(with: edit.selection), "url")
    }

    func testHeadingCycles() {
        var text = "Title"
        var levels: [String] = []
        for _ in 0..<4 {
            let edit = MarkdownFormatting.edit(.heading, text: text, selection: NSRange(location: 0, length: 0))
            text = apply(edit, to: text)
            levels.append(text)
        }
        XCTAssertEqual(levels, ["# Title", "## Title", "### Title", "Title"])
    }

    func testListPrefixesToggleOverLines() {
        let text = "milk\neggs"
        let selection = NSRange(location: 0, length: (text as NSString).length)
        let bullets = MarkdownFormatting.edit(.bullet, text: text, selection: selection)
        let listed = apply(bullets, to: text)
        XCTAssertEqual(listed, "- milk\n- eggs")

        let tasks = MarkdownFormatting.edit(.task, text: listed, selection: NSRange(location: 0, length: (listed as NSString).length))
        XCTAssertEqual(apply(tasks, to: listed), "- [ ] milk\n- [ ] eggs")

        let back = MarkdownFormatting.edit(.bullet, text: listed, selection: NSRange(location: 0, length: (listed as NSString).length))
        XCTAssertEqual(apply(back, to: listed), text)
    }

    func testListContinuation() {
        XCTAssertEqual(MarkdownFormatting.continuation(forLine: "- milk"), "- ")
        XCTAssertEqual(MarkdownFormatting.continuation(forLine: "  * eggs"), "  * ")
        XCTAssertEqual(MarkdownFormatting.continuation(forLine: "- [x] done"), "- [ ] ")
        XCTAssertEqual(MarkdownFormatting.continuation(forLine: "9. nine"), "10. ")
        XCTAssertEqual(MarkdownFormatting.continuation(forLine: "3) three"), "4) ")
        XCTAssertEqual(MarkdownFormatting.continuation(forLine: "> quote"), "> ")
        XCTAssertEqual(MarkdownFormatting.continuation(forLine: "- "), "")
        XCTAssertNil(MarkdownFormatting.continuation(forLine: "plain"))
    }

    // MARK: Diff and snippets

    func testTextDiffIsMinimal() throws {
        let change = try XCTUnwrap(TextDiff.replacement(from: "Hello world", to: "Hello brave world"))
        XCTAssertEqual(change.range, NSRange(location: 6, length: 0))
        XCTAssertEqual(change.text, "brave ")
        XCTAssertNil(TextDiff.replacement(from: "same", to: "same"))

        let removal = try XCTUnwrap(TextDiff.replacement(from: "abcdef", to: "abef"))
        XCTAssertEqual(removal.range, NSRange(location: 2, length: 2))
        XCTAssertEqual(removal.text, "")
    }

    func testTextDiffKeepsSurrogatePairsWhole() throws {
        let old = "a\u{1F600}b" as NSString
        let new = "a\u{1F601}b" as NSString
        let change = try XCTUnwrap(TextDiff.replacement(from: old, to: new))
        XCTAssertEqual(change.range, NSRange(location: 1, length: 2))
        XCTAssertEqual(change.text, "\u{1F601}")
    }

    func testSnippetParts() {
        let parts = SnippetText.parts("the \u{2}cell\u{3} wall")
        XCTAssertEqual(parts, [
            SnippetText.Part(text: "the ", isMatch: false),
            SnippetText.Part(text: "cell", isMatch: true),
            SnippetText.Part(text: " wall", isMatch: false),
        ])
        XCTAssertEqual(SnippetText.plain("the \u{2}cell\u{3} wall"), "the cell wall")
    }

    func testPreviewSkipsFrontMatterAndMarkers() {
        let text = "---\ntitle: X\n---\n# Heading\n\n- **bold** item\n[[Other|alias]] text"
        XCTAssertEqual(MarkdownPreview.lines(text), ["Heading", "bold item", "alias text"])
        XCTAssertEqual(MarkdownPreview.tags("Notes #bio and #course/physics #third", count: 2), ["#bio", "#course/physics"])
    }

    /// Train 5: the iPad tiles of Voice notes showed `<!-- inkstead:text id=… -->` as their first line.
    func testPreviewLeavesOutHtmlComments() {
        let voice = "# Inbox\n\n<!-- inkstead:text id=v_t note=\"a b\" -->\nJust text\n<!-- inkstead:voice id=v_1 dur=4.2 -->\nSpoken"
        XCTAssertEqual(MarkdownPreview.lines(voice, title: "Inbox"), ["Just text", "Spoken"])
        XCTAssertEqual(MarkdownPreview.lines("Before <!-- hidden --> after"), ["Before  after"])
        XCTAssertEqual(MarkdownPreview.lines("<!-- one\ntwo -->\nShown"), ["Shown"])
        // A comment in a code block is text.
        XCTAssertEqual(MarkdownPreview.lines("```\n<!-- code -->\n```"), [])
        // An unclosed comment inside a line is text, and the lines after it stay.
        XCTAssertEqual(MarkdownPreview.lines("Kept <!-- text\nNext"), ["Kept <!-- text", "Next"])
    }

    func testPreviewSkipsHeadingEqualToTitle() {
        let text = "---\ncourse: Physics\n---\n# The pendulum\n\nSecond lab.\n## Method"
        XCTAssertEqual(MarkdownPreview.lines(text, title: "The pendulum"), ["Second lab.", "Method"])
        XCTAssertEqual(MarkdownPreview.lines("# the Pendulum #\nText", title: "The pendulum"), ["Text"])
        // A different heading, or a heading that is not first, stays.
        XCTAssertEqual(MarkdownPreview.lines("# Lab 3: springs\nText", title: "Lab 3 springs"), ["Lab 3: springs", "Text"])
        XCTAssertEqual(MarkdownPreview.lines("Intro\n# Notes", title: "Notes"), ["Intro", "Notes"])
        XCTAssertEqual(MarkdownPreview.lines("The pendulum\nText", title: "The pendulum"), ["The pendulum", "Text"])
    }

    func testRightToLeftDetection() {
        XCTAssertTrue(MarkdownStyler.startsRightToLeft("  ملاحظات المحاضرة"))
        XCTAssertFalse(MarkdownStyler.startsRightToLeft("1. Notes ملاحظات"))
        XCTAssertFalse(MarkdownStyler.startsRightToLeft("123"))
    }
}
