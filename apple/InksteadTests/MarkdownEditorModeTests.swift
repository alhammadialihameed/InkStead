// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// #184: which editor a note opens in, and the edits of the Simple bar.
final class MarkdownEditorModeTests: XCTestCase {
    private var defaults: UserDefaults!
    private var store: MarkdownEditorModeStore!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "MarkdownEditorModeTests")
        defaults.removePersistentDomain(forName: "MarkdownEditorModeTests")
        store = MarkdownEditorModeStore(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: "MarkdownEditorModeTests")
        super.tearDown()
    }

    /// The same default as Android with Lumen: a device without its own choice opens notes in Advanced.
    func testAdvancedIsTheDefault() {
        XCTAssertEqual(store.deviceDefault, .advanced)
        XCTAssertNil(store.override(for: "a.md"))
        XCTAssertEqual(store.openMode(for: "a.md"), .advanced)
    }

    func testForThisNoteOnlySetsAnOverride() {
        store.choose(.simple, for: "a.md", forEveryNote: false)
        XCTAssertEqual(store.openMode(for: "a.md"), .simple)
        XCTAssertEqual(store.openMode(for: "b.md"), .advanced)
        XCTAssertEqual(store.deviceDefault, .advanced)
    }

    func testForEveryNoteSetsTheDefaultAndClearsTheOverride() {
        store.choose(.simple, for: "a.md", forEveryNote: false)
        store.choose(.advanced, for: "b.md", forEveryNote: false)
        store.choose(.simple, for: "b.md", forEveryNote: true)
        XCTAssertEqual(store.deviceDefault, .simple)
        XCTAssertNil(store.override(for: "b.md"))
        XCTAssertEqual(store.openMode(for: "c.md"), .simple)
        // Another note's own choice holds.
        store.choose(.advanced, for: "c.md", forEveryNote: false)
        XCTAssertEqual(store.openMode(for: "c.md"), .advanced)
        XCTAssertEqual(store.openMode(for: "a.md"), .simple)
    }

    func testRestoreDefaultKeepsTheNotesOwnChoice() {
        store.choose(.simple, for: "a.md", forEveryNote: true)
        store.choose(.simple, for: "b.md", forEveryNote: false)
        store.restoreDefault()
        XCTAssertEqual(store.deviceDefault, .advanced)
        XCTAssertEqual(store.openMode(for: "a.md"), .advanced)
        XCTAssertEqual(store.openMode(for: "b.md"), .simple)
    }

    func testTheOverrideFollowsARename() {
        store.choose(.simple, for: "Old.md", forEveryNote: false)
        store.moveOverride(from: "Old.md", to: "New.md")
        XCTAssertNil(store.override(for: "Old.md"))
        XCTAssertEqual(store.openMode(for: "New.md"), .simple)
    }

    func testAnUnknownStoredValueFallsBackToAdvanced() {
        defaults.set("fancy", forKey: MarkdownEditorModeStore.defaultKey)
        defaults.set("fancy", forKey: MarkdownEditorModeStore.overrideKey("a.md"))
        XCTAssertEqual(store.openMode(for: "a.md"), .advanced)
    }

    // MARK: Text styles (Aa)

    private func styled(_ style: SimpleTextStyle, _ text: String, at location: Int = 0, length: Int = 0) -> String {
        let edit = SimpleTextStyle.edit(style, text: text, selection: NSRange(location: location, length: length))
        return (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
    }

    func testTextStylesReplaceTheLineMarker() {
        XCTAssertEqual(styled(.title, "Hello"), "# Hello")
        XCTAssertEqual(styled(.heading, "# Hello"), "## Hello")
        XCTAssertEqual(styled(.subheading, "## Hello"), "### Hello")
        XCTAssertEqual(styled(.body, "### Hello"), "Hello")
        XCTAssertEqual(styled(.body, "#### Hello"), "Hello")
        XCTAssertEqual(styled(.quote, "## Hello"), "> Hello")
        XCTAssertEqual(styled(.title, "> Hello"), "# Hello")
        XCTAssertEqual(styled(.heading, "one\ntwo", at: 5), "one\n## two")
        XCTAssertEqual(styled(.title, ""), "# ")
    }

    func testTextStylesSetEverySelectedLine() {
        XCTAssertEqual(styled(.quote, "one\n## two\nthree", at: 1, length: 6), "> one\n> two\nthree")
    }

    func testTheCurrentStyleIsReadFromTheCursorsLine() {
        XCTAssertEqual(SimpleTextStyle.current(in: "a\n## b", at: 4), .heading)
        XCTAssertEqual(SimpleTextStyle.current(in: "# a\nb", at: 1), .title)
        XCTAssertEqual(SimpleTextStyle.current(in: "> a", at: 3), .quote)
        XCTAssertEqual(SimpleTextStyle.current(in: "###### a", at: 0), .subheading)
        // A tag is no heading.
        XCTAssertEqual(SimpleTextStyle.current(in: "#tag", at: 0), .body)
        XCTAssertEqual(SimpleTextStyle.current(in: "", at: 0), .body)
    }

    func testTextStyleKeepsTheCursorInTheWords() {
        let edit = SimpleTextStyle.edit(.title, text: "Hello", selection: NSRange(location: 3, length: 0))
        XCTAssertEqual(edit.selection, NSRange(location: 5, length: 0))
        let back = SimpleTextStyle.edit(.body, text: "# Hello", selection: NSRange(location: 1, length: 0))
        XCTAssertEqual(back.selection.location, 0)
    }

    func testTheBarsOtherButtonsWritePlainMarkdown() {
        func applied(_ action: MarkdownFormatting.Action, _ text: String, _ selection: NSRange) -> String {
            let edit = MarkdownFormatting.edit(action, text: text, selection: selection)
            return (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
        }
        XCTAssertEqual(applied(.bold, "a word", NSRange(location: 2, length: 4)), "a **word**")
        XCTAssertEqual(applied(.bullet, "milk", NSRange(location: 0, length: 0)), "- milk")
        XCTAssertEqual(applied(.task, "- milk", NSRange(location: 0, length: 0)), "- [ ] milk")
        XCTAssertEqual(applied(.wikilink, "Plan", NSRange(location: 0, length: 4)), "[[Plan]]")
    }

    // MARK: "/" for blocks (flow 3, M9)

    private func slash(_ text: String, at caret: Int? = nil) -> SlashQuery? {
        SlashTrigger.query(in: text as NSString, caret: caret ?? (text as NSString).length)
    }

    func testSlashOpensAtTheStartOfALineOrAfterWhitespace() {
        XCTAssertEqual(slash("/"), SlashQuery(start: 0, query: ""))
        XCTAssertEqual(slash("/tab"), SlashQuery(start: 0, query: "tab"))
        XCTAssertEqual(slash("one\n  /ma"), SlashQuery(start: 6, query: "ma"))
        XCTAssertEqual(slash("\t/"), SlashQuery(start: 1, query: ""))
        XCTAssertEqual(slash("/tab", at: 2), SlashQuery(start: 0, query: "t"))
        XCTAssertEqual(SlashQuery(start: 6, query: "ma").range, NSRange(location: 6, length: 3))
    }

    func testSlashStaysShutInTextAndAfterASpace() {
        XCTAssertNil(slash("a/"))
        XCTAssertNil(slash("http://x"))
        XCTAssertNil(slash("/tab "))
        XCTAssertNil(slash("/two words"))
        XCTAssertNil(slash("//"))
        XCTAssertNil(slash("/\n"))
        XCTAssertNil(slash(""))
    }

    @MainActor
    func testSlashUsesTheInsertMenusItemsInTheirOrder() {
        let ids = InsertBlockMenu.items(canInk: true).map(\.id)
        XCTAssertEqual(ids, ["handwriting", "table", "callout", "math", "code", "diagram", "columns2", "columns3", "embed", "template"])
        XCTAssertEqual(InsertBlockMenu.items(canInk: false).first?.id, "table")
    }

    @MainActor
    func testSlashFiltersByTitle() {
        let items = InsertBlockMenu.items(canInk: true)
        func ids(_ query: String) -> [String] { SlashTrigger.filter(items, query: query, title: \.title).map(\.id) }
        XCTAssertEqual(ids(""), items.map(\.id))
        XCTAssertEqual(ids("tab"), ["table"])
        XCTAssertEqual(ids("BLOCK"), ["handwriting", "math", "code"])
        XCTAssertEqual(ids("columns"), ["columns2", "columns3"])
        XCTAssertEqual(ids("temp"), ["template"])
        XCTAssertEqual(ids("zzz"), [])
    }

    // MARK: Callouts (flow 3, M6)

    @MainActor
    func testTheDesignsSixCalloutsComeFirstAndTheRestUnderMore() {
        XCTAssertEqual(InsertBlockMenu.callouts, ["note", "tip", "warning", "danger", "example", "quote"])
        let more = InsertBlockMenu.moreCallouts
        XCTAssertTrue(Set(more).isDisjoint(with: InsertBlockMenu.callouts))
        XCTAssertEqual(Set(more + InsertBlockMenu.callouts), Set(StubKnowledge.builtInCallouts.map(\.name)))
    }
}
